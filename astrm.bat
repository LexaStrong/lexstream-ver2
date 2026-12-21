@echo off
setlocal

if not exist ".env" (
    echo .env file not found in the directory. Creating a default .env file...
    echo Please update the .env file with your actual API URL and Simkl credentials for the application to work properly.
    (
        echo COMMENTUM_API_URL=your_api_url
        echo SIMKL_CLIENT_ID=your_simkl_client_id
        echo SIMKL_CLIENT_SECRET=your_simkl_client_secret
    ) > .env
)

@REM Windows Inno Setup packaging commented out for future desktop updates:
@REM if "%1" == "pack" (
@REM      if "%2" == "win" (
@REM         echo Building windows setup executable.
@REM         echo Running command: flutter pub run inno_bundle:build --release --build-args="--dart-define-from-file=.env"
@REM         flutter pub run inno_bundle:build --release --build-args="--dart-define-from-file=.env"
@REM         exit /b 0
@REM     )
@REM     if "%2" == "windows" (
@REM         echo Building windows setup executable.
@REM         echo Running command: flutter pub run inno_bundle:build --release --build-args="--dart-define-from-file=.env"
@REM         flutter pub run inno_bundle:build --release --build-args="--dart-define-from-file=.env"
@REM         exit /b 0
@REM     ) else (
@REM         echo "Only windows packaging is supported at the moment. Please specify 'windows' as the second argument."
@REM         exit /b 1
@REM     )
@REM )

echo Running command: flutter %* --dart-define-from-file=.env

flutter %* --dart-define-from-file=.env