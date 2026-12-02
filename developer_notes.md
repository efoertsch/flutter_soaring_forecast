Using NGROK to redirect app web request to my local Drupal server to test access to needed Soaringforecast files
    1. Installed NGROK on mac
            brew install --cask ngrok
    2. Signed up for NGROK free account and created auth token, then applied that on mac
            ngrok config add-authtoken xxxxxxxxx
    3. Create endpoint in NGROK 'Forward to a service running on a machine'
        My server https://drupal-gbsc.ddev.site:33000/  
    4. DDEV has built in ngrok integration. In terminal window run
        ddev share
    5. Update SOARINGFORECAST_URL in constants.dart to point to ngrok url - 'https://prelaw-squiggly-moneybags.ngrok-free.dev/'
    6. Run dart  run build_runner build  --delete-conflicting-outputs   to rebuild api calls
    7. Debug
    8. Remember to switch SOARINGFORECAST_URL back to point to soargbsc.net


Creating new/updated SUA files
Installed OpenAir parser to convert sua files in OpenAir format from WorldWide Turnpoint Exchange to geojson format.
        mkdir openair-project && cd openair-project
        npm init -y
        npm install @openaip/openair-parser

    To run the parser:
    cd openair-project
    node ./node_modules/@openaip/openair-parser/dist/cli.js \
            --version 1.0
            --input-filepath ~/Downloads/strlng35.txt \
            --output-filepath ~/Downloads/sterling9_sua.geojson    //Increase file number and update sua_regions.json to match

    Various terminalogy may be needed to updated files to get parser to successfully convert to geojson.
    Regex changes where made in Geany editor
	    •  AL SFC   -> AL GND
	    • AL 4300 MSL or AH 4300 MSL  -> 4300ft AMSL or AH 4300ft AMSL  
                regex  - ((?:AH|AL)\s+\d+)\s*MSL   \1ft AMSL
         AH 4000MSL -> AH 4000ft MSL     
                 ((?:AH|AL)\s+\d+)(AGL)   \1ft \2
        AH 10000AGL -> AH 10000ft AGL
                ((?:AH|AL)\s+\d+)\s*AGL         \1ft AGL

        AN UNLIM  ->  AH UNL
    
    Remember to update sua_regions.json to match new sua file names.
    Upload sua_regions.json and .geojson files to   .../soaringforecast directory on server


Web - WIP
1.  To run app on Chrome browser you need to disable CORS and run with the same port number
    so the drift database will not be recreated each time
    a. Edit Run/Edit Configurations. In Additional run args add:
        web-server --web-browser-flag "--disable-web-security" --wasm --web-port 8080
2. As alternative
       a. In Android Studio, open 2 terminal windows
       b. In the first terminal window, execute:
           flutter run -d web-server --web-browser-flag "--disable-web-security" --wasm --web-port 8080
       c. In the second terminal window, execute:
           open -na "Google Chrome" --args --user-data-dir="/tmp/chrome_dev" --disable-web-security http://localhost:8080

iOS
If you make changes to ios Info.plist, remove the app from simulator, then run fluttter clean, flutter run.
The values in Info.plist are cached on simulator and extreme measures needed to get app updates into device. 

Find directory of current iOS simulator running
xcrun simctl get_app_container booted org.soaringforecast.rasp data

Duplicate values in a dropdown bug
If testing in Android emulator and getting an error when launching about duplicate values in a dropdown, comment out the call to the Workmanager in main.dart
Just remember to remove it when creating release code.


Checking records in drift(sqlite database)
1. Flutter dev tools extension (icon on right) opens up a drift viewer but it didn't allow direct viewing the database.
   I could validate the database or download it, but not view it directly
2. To view database downloaded, I used DB Browser for SQLite on my Mac.
  


Glider Polar info used in task Estimated Flight logic
1. Polar info was obtained from Github XCSOAR -> XCSoar/src/Polar/PolarStore.cpp
2. The cpp file was editted to remove comments and extraneous stuff to get CSV format that could then be 
imported into a Google Sheet - https://docs.google.com/spreadsheets/d/11s6b0BEiOLh2ITzhs9nVlh9HWSmoBeUtlxkrAEwkKUs/edit?usp=sharing
3. The sheet was formatted, column headers added, etc. 
4. The 'Polar JSON' tab and formulas were created to format the 'PolarData' tab data to a form that was
then copied/pasted into the assets/json/gliders.json  file.

!!! MacOS updates may overwrite the httpd.conf file. If don't get proper response from local server check
!!! to make sure httpd.conf is correct.
Stuff I forget for configuring local RASP server on my Mac.
This doesn't cover setting up getting a copy of the prod RASP html/forecast files  (ask Steve Paavola)
and nor setting up the Apache server to run RASP website
There are probably easier ways to do this but...
1. Apache config file at /private/etc/apache2/httpd.conf
2. Open term
3. cd /private/etc/apache2
4. sudo nano httpd.conf
5. Scroll down and comment out current DocumentRoot
6. Uncomment #DocumentRoot "/Users/ericfoertsch/Sites/rasp/HTML"
7. Stop/start server
   sudo apachectl stop
   sudo apachectl start
8. Open browser and go to http://127.0.0.1/  to ensure server running
9. To compile app to use local server comment/uncomment lines in Constants file
   Set ip address/port to current laptop address (.11 is likely to change)
   const String RASP_BASE_URL ='http://192.168.1.7/'   <<< Final number may change so check
10. Regen the api's
    dart run build_runner build  --delete-conflicting-outputs

Installing perl visual debugger. 
1. Found StackOverflow reference to install debugger via 
   sudo cpan Tk
   sudo cpan Devel::ptkdb
2. Looked like Tk install, but ptkdb install kept falling as it couldn't find Tk.pm
3. Found link to install Tk.pm
   sudo perl -MCPAN -e shell
   at prompt did install Tk
4. Reran sudo cpan Devel::ptkdb

Debugging server side perl scripts
The perl visual debugger was used to help trace and debug changes in  get_estimated_flight_avg.PL - a
server side perl script used to get estimated task info (leg/task time, estimated climb rates, etc)
From the local RASP sever cgi directory, the perl script was executed via:
   perl -d:ptkdb get_estimated_flight_avg.PL ../NewEngland/2023-08-11/gfs NewEngland  d2 1000x  "LS-4" 1 "-0.00020,0.03500,-2.19000" 0.9092095622654608 1.0 turnpts ",42.42616666666667,-71.79383333333332,Ster,2,43.3705,-72.368,Clar,3,42.100833333333334,-72.03883333333333,Sout,4,42.42616666666667,-71.79383333333332,Ster"

For executing skip to get Local Forecast via get_multirasp_blipspot:
  curl "http://192.168.1.7/cgi/get_multirasp_blipspot.cgi?region=NewEngland&date=2023-08-11&model=gfs&time=1000%401100%401200%401300%401400%401500%401600%401700%401800&lat=42.805&lon=-72.00283333333333&param=experimental1%40zsfclcldif%40zsfclcl%40zblcldif%40zblcl%40wstar%40sfcwind0spd%40sfcwind0dir%40sfcwindspd%40sfcwinddir%40blwindspd%40blwinddir%40bltopwindspd%40bltopwinddir"

Direct call to extract.blipspot.PL (For testing on local server)
perl extract.blipspot.PL /Users/ericfoertsch/Sites/rasp/HTML/NewEngland/2023-08-11/gfs NewEngland 42.805 -72.00283333333333 0 1000 1100 1200 1300 1400 1500 1600 1700 1800 experimental1 zsfclcldif zsfclcl zblcldif zblcl wstar sfcwind0spd sfcwind0dir sfcwindspd sfcwinddir blwindspd blwinddir bltopwindspd bltopwinddir

Apache2 error log on Mac can be listed via:
    cat /var/log/apache2/error_log


TODO: implement flutter_flavorizr - https://pub.dev/packages/flutter_flavorizr

Development:

For Android:

Two flavors have been created - dev and prod.
Options to execute/build the different flavors
1. Go to Run/Edit Configurations
    1. Under Flutter/main.dart and 'Additional run args' add '--flavor dev' (or prod)
    2. With this option you can click on run/debug icons

2. From the terminal window
    1. Start an emulator if needed
    2. Execute from terminal (can't click on run/debug icons)
       flutter run --flavor dev (or prod)
    3. Note this ties up terminal and you need to cntrl-c to stop

For iOS:
1. Currently just the one flavor. If need be  Remove the Android flavor from Run/Edit
    1. Under Flutter/main.dart and 'Additional run args' remove '--flavor dev'


Production:

!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!
Prior to production compile, ensure proper RASP_BASE_URL value is set
for Production and the API's are regen'ed.  <<<<<<<
!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!


For any production release:
1. Update release number in pubspec.yml

iOS release

Apple signing certificates may expire and need to be renewed. Because I don't have an iPhone I need
to manually manage generating and assigning new certificates. I found instructions via google query
"update expired provisioning profile for iOS app"

After repeated warnings ' warning: The iOS deployment target 'IPHONEOS_DEPLOYMENT_TARGET' is set to 8.0, but
the range of supported deployment target versions is 11.0 to 16.1.99.'
1. Based on https://stackoverflow.com/questions/63973136/the-ios-deployment-target-iphoneos-deployment-target-is-set-to-8-0-in-flutter)
    1. Added line in ios/Podfile
       config.build_settings.delete 'IPHONEOS_DEPLOYMENT_TARGET'

2. If generating un-obfuscated code:
    1. flutter build ipa
    2. Invariably gives error:
        1. Encountered error while creating the IPA:
           error: exportArchive: "Runner.app" requires a provisioning profile.
           Try distributing the app in Xcode: "open /Users/ericfoertsch/Documents/git/flutter_soaring_forecast/build/ios/archive/Runner.xcarchive"
    3. So execute given command:
        1. open /Users/ericfoertsch/Documents/git/flutter_soaring_forecast/build/ios/archive/Runner.xcarchive


2. To generate obfuscated code:
    1. Execute build command:
       flutter build ipa --obfuscate --split-debug-info=build/app/outputs/symbols
    2. If it builds successfully but gives above error, try in terminal
       open /Users/ericfoertsch/Documents/git/flutter_soaring_forecast/build/ios/archive/Runner.xcarchive
   3. If builds ok, use Transporter (installed on Mac) to upload .xcarchive to App Store.


Android release
Reference obfuscate process at https://docs.flutter.dev/deployment/obfuscate
1. Make sure build.gradle has correct package name
2. To create an APK, install from AS terminal (for testing before creating bundle).
   Note that you will need to uninstall any Play Store version as signing doesn't match
   (Apk gets your laptop signature, Play app bundle gets Googles)
   flutter build apk --flavor prod --split-per-abi --obfuscate --split-debug-info=./android/release_debug_symbols
3. Install apk (check - make sure apk path and name correct based on build output ) based on device architecture.
   Example below is for arm (Samsung) device.
      adb install build/app/outputs/flutter-apk/app-armeabi-v7a-prod-release.apk 
   For Pixel
      adb install build/app/outputs/flutter-apk/app-arm64-v8a-prod-release.apk
4. To create app bundle:
   flutter build appbundle  --flavor prod --obfuscate --split-debug-info=./android/release_debug_symbols

   In this case output went to: build/app/outputs/bundle/prodRelease/app-prod-release.aab
5. Upload to Play Store test track or test app bundle using bundletool (https://github.com/google/bundletool).
6. Upload symbols file to play store:
   Files to upload: https://stackoverflow.com/questions/62568757/playstore-error-app-bundle-contains-native-code-and-youve-not-uploaded-debug/68778908#68778908
   How to upload: https://docs.unity3d.com/ru/2021.1/Manual/android-symbols.html#:~:text=To%20do%20this%2C%20click%20the,zip).&text=After%20you%20upload%20the%20symbols,information%20on%20what%20went%20wrong.
   If get upload error about the zip file having Mac symbols
      https://stackoverflow.com/questions/76621039/flutter-the-native-debug-symbols-contain-an-invalid-directory-macosx-when-up

   zip -d Archive.zip "__MACOSX*" 



