import 'dart:io';

import 'package:after_layout/after_layout.dart';
import 'package:cupertino_will_pop_scope/cupertino_will_pop_scope.dart';
import 'package:file_picker/file_picker.dart'
    show DarwinOptions, LinuxOptions, PlatformFile, FilePickerStatus, FilePicker, FileType, WindowsOptions, DarwinAssetRepresentationMode;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_soaring_forecast/main.dart';
import 'package:flutter_soaring_forecast/soaring/app/common_widgets.dart';
import 'package:flutter_soaring_forecast/soaring/app/constants.dart';
import 'package:flutter_soaring_forecast/soaring/app/custom_styles.dart';
import 'package:flutter_soaring_forecast/soaring/drift/turnpoint/turnpoints.dart';
import 'package:flutter_soaring_forecast/soaring/fileutils/file_utils.dart';
import 'package:flutter_soaring_forecast/soaring/turnpoints/bloc/turnpoint_bloc.dart';
import 'package:flutter_soaring_forecast/soaring/turnpoints/bloc/turnpoint_event.dart';
import 'package:flutter_soaring_forecast/soaring/turnpoints/bloc/turnpoint_state.dart';
import 'package:flutter_soaring_forecast/soaring/turnpoints/cup/cup_styles.dart';
import 'package:flutter_soaring_forecast/soaring/turnpoints/ui/turnpoint_edit_view.dart';
import 'package:flutter_soaring_forecast/soaring/turnpoints/ui/turnpoint_overhead_view.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../app/web_launcher.dart' show launchWebBrowser;
import '../../region_model/bloc/region_model_bloc.dart' show RegionModelBloc;
import '../../region_model/bloc/region_model_event.dart' show RegionBoundsEvent;
import '../../region_model/bloc/region_model_state.dart'
    show RegionModelState, RegionLatLngBoundsState;
import '../turnpoint_utils.dart';

class TurnpointsList extends StatefulWidget {
  final String? viewOption;
  static const String TASK_TURNPOINT_OPTION = 'TaskTurnpointOption';
  final List<Turnpoint> turnpointsForTask = [];

  TurnpointsList({Key? key, this.viewOption }) : super(key: key);

  @override
  State<TurnpointsList> createState() => _TurnpointsListState();
}

class _TurnpointsListState extends State<TurnpointsList>
    with AfterLayoutMixin<TurnpointsList> {
  final _scaffoldKey =  GlobalKey<ScaffoldMessengerState>();
  bool typing = false;
  String _searchString = "";
  static const String DOWNLOAD_FILE_FOLLOWUP = 'Download to device, then come back here and select  "Import from download file"';

  // Make sure first layout occurs
  @override
  void afterFirstLayout(BuildContext context) {
    BlocProvider.of<TurnpointBloc>(context).add(TurnpointListEvent());
  }

  @override
  Widget build(BuildContext context) {
    if (kIsWasm || !Platform.isAndroid) {
      return GestureDetector(
        onHorizontalDragUpdate: (details) {
          if (details.delta.direction >= 0) {
            _onWillPop();
          }
        },
        child: _buildSafeArea(),
      );
    } else {
      // Android
      return ConditionalWillPopScope(
        onWillPop: _onWillPop,
        shouldAddCallback: true,
        child: _buildSafeArea(),
      );
    }
  }

  Widget _buildSafeArea() {
    return SafeArea(
      maintainBottomViewPadding: true,
      child: Scaffold(
        key: _scaffoldKey,
        appBar: _getAppBar(),
        body: _getBody(),
      ),
    );
  }

  Widget _getBody() {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [_getTurnpointBlocWidget(), _regionModelListener()],
    );
  }

  BlocConsumer<TurnpointBloc, TurnpointState> _getTurnpointBlocWidget() {
    return BlocConsumer<TurnpointBloc, TurnpointState>(
      listener: (context, state) {
        if (state is TurnpointShortMessageState) {
          CommonWidgets.showInfoDialog(
            context: context,
            title: TurnpointMenu.turnpoints,
            msg: state.shortMsg,
            button1Text: StandardLiterals.OK,
            button1Function: Navigator.of(context).pop,
          );
        }
      },
      buildWhen: (previous, current) {
        return current is TurnpointsInitialState ||
            current is SearchingTurnpointsState ||
            current is TurnpointsLoadedState ||
            current is TurnpointErrorState ||
            current is TurnpointSearchMessageState ||
            current is TurnpointSearchErrorState;
      },
      builder: (context, state) {
        if (state is TurnpointsInitialState) {
          return CommonWidgets.buildLoading();
        }

        if (state is TurnpointsLoadedState) {
          if (state.turnpoints.isEmpty && _searchString.isEmpty) {
            WidgetsBinding.instance.addPostFrameCallback(
              (_) => _getImportTurnpointsDialog(true),
            );
            return Center(child: Text('No turnpoints found.'));
          }
          if (state.turnpoints.isEmpty) {
            return Center(child: Text('No turnpoints found.'));
          }
          return _getTurnpointListView(
            context: context,
            turnpoints: state.turnpoints,
            cupStyles: state.cupStyles,
          );
        }

        if (state is TurnpointErrorState) {
          WidgetsBinding.instance.addPostFrameCallback(
            (_) => CommonWidgets.showErrorDialog(
              context,
              'Turnpoints Error',
              state.errorMsg,
            ),
          );
        }
        if (state is TurnpointSearchMessageState) {
          return Center(child: Text(state.msg));
        }
        if (state is TurnpointSearchErrorState) {
          return Center(child: Text(state.errorMsg));
        }
        return Center(child: Text('Hmmm. Undefined state.'));
      },
    );
  }

  AppBar _getAppBar() {
    return AppBar(
      title: typing ? _getSearchTextBox() : Text("Turnpoints"),
      leading: BackButton(onPressed: _onWillPop),
      actions: getTurnpointMenu(),
    );
  }

  Widget _getSearchTextBox() {
    return Container(
      alignment: Alignment.centerLeft,
      color: Colors.white,
      child: TextField(
        onChanged: (searchString) {
          _searchString = searchString;
          BlocProvider.of<TurnpointBloc>(
            context,
          ).add(SearchTurnpointsEvent(searchString));
        },
        decoration: InputDecoration(
          border: OutlineInputBorder(),
          hintText: 'Enter a search term',
        ),
        // decoration:
        //     InputDecoration(border: InputBorder.none, hintText: 'Search'),
        autofocus: true,
      ),
    );
  }

  Widget _getTurnpointListView({
    required BuildContext context,
    required List<Turnpoint> turnpoints,
    required List<CupStyle> cupStyles,
  }) {
    return Expanded(
      child: ListView.separated(
        itemCount: turnpoints.length,
        itemBuilder: (BuildContext context, int index) {
          return ListTile(
            dense: true,
            contentPadding: EdgeInsets.symmetric(horizontal: 8.0),
            visualDensity: VisualDensity(horizontal: 0, vertical: -4),
            leading: IconButton(
              icon: Icon(Icons.location_searching),
              color: TurnpointUtils.getColorForTurnpointIcon(
                turnpoints[index].style,
              ),
              onPressed: () => Navigator.pushNamed(
                context,
                TurnpointViewRouteBuilder.routeName,
                arguments: TurnpointOverHeadArgs(turnpoint: turnpoints[index]),
              ),
            ),
            title: TextButton(
              onPressed: () {
                if (widget.viewOption == TurnpointsList.TASK_TURNPOINT_OPTION) {
                  _searchString = "";
                  widget.turnpointsForTask.add(turnpoints[index]);
                  ScaffoldMessenger.of(context).removeCurrentSnackBar();
                  ScaffoldMessenger.of(context).showSnackBar(
                    CommonWidgets.getSnackBarForMessage(
                      '${turnpoints[index].title} added to task ',
                    ),
                  );
                } else {
                  _displayTurnpointDetails(context, turnpoints, index);
                }
              },
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Container(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      '${turnpoints[index].code}   ${turnpoints[index].title}',
                      textAlign: TextAlign.left,
                      style: textStyleBoldBlackFontSize20,
                    ),
                  ),
                  Container(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      TurnpointUtils.getStyleDescriptionFromStyle(
                        cupStyles,
                        turnpoints[index].style,
                      ),
                      textAlign: TextAlign.left,
                      style: textStyleBoldBlack87FontSize15,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
        separatorBuilder: (context, index) {
          return Divider();
        },
      ),
    );
  }

  Future<void> _displayTurnpointDetails(
    BuildContext context,
    List<Turnpoint> turnpoints,
    int index,
  ) async {
    var value = await Navigator.pushNamed(
      context,
      TurnpointEditRouteBuilder.routeName,
      arguments: turnpoints[index].id,
    );
    processTurnpointEditResult(value);
  }

  List<Widget> getTurnpointMenu() {
    return <Widget>[
      Visibility(
        visible: !typing,
        child: IconButton(
          icon: Icon(Icons.search),
          onPressed: () {
            setState(() {
              typing = !typing;
            });
          },
        ),
      ),
      Visibility(
        visible: typing,
        child: IconButton(
          icon: Icon(Icons.close),
          onPressed: () {
            setState(() {
              typing = !typing;
              if (!typing) {
                BlocProvider.of<TurnpointBloc>(
                  context,
                ).add(TurnpointListEvent());
              }
            });
          },
        ),
      ),
      Visibility(
        visible: !typing,
        child: PopupMenuButton<String>(
          icon: Icon(Icons.more_vert),
          onSelected: handleClick,
          itemBuilder: (BuildContext context) {
            return {
              TurnpointMenu.importTurnpoints,
              TurnpointMenu.addTurnpoint,
              TurnpointMenu.exportTurnpoints,
              //TurnpointMenu.emailTurnpoints,
              TurnpointMenu.clearTurnpointDatabase,
            }.map((String choice) {
              return PopupMenuItem<String>(value: choice, child: Text(choice));
            }).toList();
          },
        ),
      ),
    ];
  }

  void handleClick(String value) {
    switch (value) {
      case TurnpointMenu.searchTurnpoints:
        break;
      case TurnpointMenu.importTurnpoints:
        _getImportTurnpointsDialog(false);
        // _goToSeeYouImport();
        break;
      case TurnpointMenu.addTurnpoint:
        _addNewTurnpoint();
        break;
      case TurnpointMenu.exportTurnpoints:
        _exportTurnpoints();
        break;
      case TurnpointMenu.emailTurnpoints:
        break;
      case TurnpointMenu.clearTurnpointDatabase:
        CommonWidgets.showInfoDialog(
          context: context,
          title: "No Turning Back If You Do!",
          msg:
              "Are you sure you want to delete all turnpoints in the database?",
          button1Text: "No",
          button1Function: _cancel,
          button2Text: "Yes",
          button2Function: _sendDeleteTurnpointsEvent,
        );

        break;
    }
  }

  Future<void> _addNewTurnpoint() async {
    var object = await Navigator.pushNamed(
      context,
      TurnpointEditRouteBuilder.routeName,
    );
    processTurnpointEditResult(object);
  }

  void processTurnpointEditResult(Object? object) {
    if (object is TurnpointEditResult) {
      if (object.returnResult == TurnpointEditReturn.noChange) {
        return;
      } else {
        // refresh list
        BlocProvider.of<TurnpointBloc>(context).add(TurnpointListEvent());
        return;
      }
    }
    return;
  }

  Future<bool> _onWillPop() async {
    if (widget.viewOption == TurnpointsList.TASK_TURNPOINT_OPTION) {
      ScaffoldMessenger.of(context).removeCurrentSnackBar();
      Navigator.of(context).pop(widget.turnpointsForTask);
    } else {
      Navigator.of(context).pop();
    }
    return true;
  }

  _cancel() {
    Navigator.of(context, rootNavigator: true).pop();
  }

  // Function used in dialog (where you can't use _sendEvent as function directly
  // as it get immediately executed.
  _sendDeleteTurnpointsEvent() {
    Navigator.of(context, rootNavigator: true).pop();
    _sendEvent(DeleteAllTurnpointsEvent());
  }

  _sendEvent(TurnpointEvent event) {
    BlocProvider.of<TurnpointBloc>(context).add(event);
  }

  void _exportTurnpoints() async {
    checkFileAccess(
      permissionGrantedFunction: _sendDownloadTurnpointsToFileEvent,
      requestPermissionFunction: _openAppSettingsFunction,
      permissionDeniedFunction: _openAppSettingsFunction,
    );
  }

  void _sendDownloadTurnpointsToFileEvent() {
    _sendEvent(DownloadTurnpointsToFile());
  }

  Future<void> _openAppSettingsFunction() async {
    await openAppSettings();
  }

  void _getImportTurnpointsDialog(bool noTurnpointsFound) {
    CommonWidgets.showListTilesDialog(
      context: context,
      title: TurnpointMenu.importTurnpoints,
      textMessage: noTurnpointsFound
          ? "No turnpoints found. How would you like to add some?"
          : "How would you like to add some?",
      barrierDismissible: false,
      listTiles: [
        ListTile(
          tileColor: Colors.blue.shade50,
          title: Text(
            'Direct from TurnpointManager for current forecast region',
          ),
          onTap: () {
            Navigator.pop(context);
            _getCurrentRegionBounds();
          },
          shape: _getTurnpointsListTileShape(),
        ),
        ListTile(
          tileColor: Colors.blue.shade50,
          title: Text('Import from download file'),
          //subtitle: Text('PA turnpoints'),
          onTap: () {
            Navigator.pop(context);
            _pickFiles();
          },
          shape: _getTurnpointsListTileShape(),
        ),
        ListTile(
          tileColor: Colors.blue.shade50,
          title: Text('Select from TurnpointManager'),
          subtitle: Text(DOWNLOAD_FILE_FOLLOWUP),
          onTap: () {
            Navigator.pop(context);
            launchWebBrowser(TURNPOINT_MANAGER , "");
          },
          shape: _getTurnpointsListTileShape(),
        ),
        ListTile(
          tileColor: Colors.blue.shade50,
          title: Text('Select from WorldWide Turnpoint Exchange'),
          subtitle: Text(DOWNLOAD_FILE_FOLLOWUP),
          onTap: () {
            Navigator.pop(context);
            launchWebBrowser(WORLDWIDE_SOARING_TURNPOINT_EXCHANGE_URL, "TP");
          },
          shape: _getTurnpointsListTileShape(),
        ),
      ],
      cancelButtonText: 'Cancel',
    );
  }

  RoundedRectangleBorder _getTurnpointsListTileShape() {
    return RoundedRectangleBorder(
      side: BorderSide(color: Colors.black, width: 1),
      borderRadius: BorderRadius.circular(12),
    );
  }

  _regionModelListener() {
    return BlocListener<RegionModelBloc, RegionModelState>(
      listener: (context, state) async {
        if (state is RegionLatLngBoundsState) {
          // note this goes to TurnpointBloc not RegionModelBloc
          _sendEvent(
            GetTurnpointsFromTurnpointManagerForRegionEvent(state.latLngBounds),
          );
          return;
        }
      },
      child: SizedBox.shrink(),
    );
  }

  void _getCurrentRegionBounds() {
    context.read<RegionModelBloc>().add(RegionBoundsEvent());
  }

  void _pickFiles() async {
    bool hasUserAborted = true;
    List<PlatformFile>? pickedFiles;
    try {
      pickedFiles = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['cup'],
        onFileLoading: (FilePickerStatus status) =>
            debugPrint(status.toString()),
        //allowedExtensions: <String>["cup"],
        dialogTitle: "Select CUP File",
        windowsOptions: WindowsOptions(
          lockParentWindow: true, // <-- Moved here
        ),
        linuxOptions: LinuxOptions(
          lockParentWindow: true, // <-- Moved here
        ),
        darwinOptions: DarwinOptions(
          assetRepresentationMode: DarwinAssetRepresentationMode.current
        ),
      );
      hasUserAborted = pickedFiles.isEmpty;
    } on PlatformException catch (e) {
      _logException('Unsupported operation: $e');
    } catch (e) {
      _logException(e.toString());
    }
    if (!mounted) return;

    if (!hasUserAborted && pickedFiles != null) {
      _sendEvent(
        ImportTurnpointsFromFileEvent(pickedFiles.first),
      );
    } else {
      CommonWidgets.showInfoDialog(
        context: context,
        title: TurnpointMenu.importTurnpoints,
        msg: "No turnpoint file selected",
        button1Text: StandardLiterals.OK,
        button1Function: Navigator.of(context).pop,
      );
    }
  }

  void _logException(String message) {
    debugPrint(message);
    _scaffoldKey.currentState?.hideCurrentSnackBar();
    _scaffoldKey.currentState?.showSnackBar(
      SnackBar(
        content: Text(message, style: const TextStyle(color: Colors.white)),
      ),
    );
  }
}
