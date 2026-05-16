@echo off
setlocal EnableExtensions EnableDelayedExpansion

rem ============================================================
rem  Decompyle++ (pycdc / pycdas) - Build script
rem  Targets: Visual Studio Community (MSVC) on Windows x64
rem ============================================================
rem  Usage:
rem      build.bat                 -> Release build (default)
rem      build.bat Debug           -> Debug build
rem      build.bat Release clean   -> wipe build dir then Release
rem      build.bat Release test    -> Release build then run tests
rem ============================================================

set "PROJECT_ROOT=%~dp0"
if "%PROJECT_ROOT:~-1%"=="\" set "PROJECT_ROOT=%PROJECT_ROOT:~0,-1%"

set "BUILD_TYPE=%~1"
if "%BUILD_TYPE%"=="" set "BUILD_TYPE=Release"

set "EXTRA_FLAG=%~2"
set "BUILD_DIR=%PROJECT_ROOT%\build"

if /I "%EXTRA_FLAG%"=="clean" (
    echo [*] Cleaning build directory: %BUILD_DIR%
    if exist "%BUILD_DIR%" rmdir /S /Q "%BUILD_DIR%"
)

rem ---- Locate Visual Studio via vswhere -----------------------
set "VSWHERE=%ProgramFiles(x86)%\Microsoft Visual Studio\Installer\vswhere.exe"
if not exist "%VSWHERE%" set "VSWHERE=%ProgramFiles%\Microsoft Visual Studio\Installer\vswhere.exe"
if not exist "%VSWHERE%" (
    echo [-] vswhere.exe not found. Is Visual Studio Installer present?
    exit /b 1
)

set "VS_INSTALL="
for /f "usebackq tokens=*" %%i in (`"%VSWHERE%" -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath`) do set "VS_INSTALL=%%i"

if not defined VS_INSTALL (
    echo [-] No Visual Studio installation with C++ tools found.
    echo     Install "Desktop development with C++" workload via VS Installer.
    exit /b 1
)

echo [+] Visual Studio: %VS_INSTALL%

rem ---- Locate VS-bundled CMake / Ninja ------------------------
set "VS_CMAKE=%VS_INSTALL%\Common7\IDE\CommonExtensions\Microsoft\CMake\CMake\bin\cmake.exe"
set "VS_NINJA_DIR=%VS_INSTALL%\Common7\IDE\CommonExtensions\Microsoft\CMake\Ninja"

set "CMAKE_EXE="
if exist "%VS_CMAKE%" set "CMAKE_EXE=%VS_CMAKE%"

if not defined CMAKE_EXE (
    where cmake >nul 2>nul
    if not errorlevel 1 set "CMAKE_EXE=cmake"
)

if not defined CMAKE_EXE (
    echo [-] CMake not found in VS install nor on PATH.
    exit /b 1
)
echo [+] CMake: %CMAKE_EXE%

set "USE_NINJA=0"
if exist "%VS_NINJA_DIR%\ninja.exe" (
    set "PATH=%VS_NINJA_DIR%;%PATH%"
    set "USE_NINJA=1"
    echo [+] Ninja: %VS_NINJA_DIR%\ninja.exe
)

rem ---- Setup MSVC environment (x64) ---------------------------
set "VCVARS=%VS_INSTALL%\VC\Auxiliary\Build\vcvars64.bat"
if not exist "%VCVARS%" (
    echo [-] vcvars64.bat not found at "%VCVARS%"
    exit /b 1
)

echo [*] Initialising MSVC x64 environment...
call "%VCVARS%" >nul
if errorlevel 1 (
    echo [-] Failed to initialise vcvars64
    exit /b 1
)

rem ---- Configure ----------------------------------------------
if not exist "%BUILD_DIR%" mkdir "%BUILD_DIR%"

if "%USE_NINJA%"=="1" (
    echo [*] Configuring with Ninja [%BUILD_TYPE%] ...
    "%CMAKE_EXE%" -S "%PROJECT_ROOT%" -B "%BUILD_DIR%" -G "Ninja" -DCMAKE_BUILD_TYPE=%BUILD_TYPE% -DCMAKE_C_COMPILER=cl -DCMAKE_CXX_COMPILER=cl
) else (
    echo [*] Configuring with MSBuild [%BUILD_TYPE%] ...
    "%CMAKE_EXE%" -S "%PROJECT_ROOT%" -B "%BUILD_DIR%" -A x64
)
if errorlevel 1 (
    echo [-] CMake configure failed.
    exit /b 1
)

rem ---- Build ---------------------------------------------------
echo [*] Building targets: pycdc, pycdas ...
"%CMAKE_EXE%" --build "%BUILD_DIR%" --config %BUILD_TYPE% --parallel
if errorlevel 1 (
    echo [-] Build failed.
    exit /b 1
)

rem ---- Determine output directory -----------------------------
set "OUT_DIR=%BUILD_DIR%"
if "%USE_NINJA%"=="0" set "OUT_DIR=%BUILD_DIR%\%BUILD_TYPE%"

echo.
echo [+] Build succeeded.
echo     pycdc.exe  : %OUT_DIR%\pycdc.exe
echo     pycdas.exe : %OUT_DIR%\pycdas.exe

rem ---- Optional: run tests ------------------------------------
if /I "%EXTRA_FLAG%"=="test" goto run_tests
if /I "%~3"=="test" goto run_tests
goto end

:run_tests
echo.
echo [*] Running tests...
where python >nul 2>nul
if errorlevel 1 (
    echo [-] Python 3 not found on PATH; cannot run tests.
    exit /b 1
)
pushd "%OUT_DIR%"
python "%PROJECT_ROOT%\tests\run_tests.py"
set "TEST_RC=%ERRORLEVEL%"
popd
if not "%TEST_RC%"=="0" (
    echo [-] Tests failed (exit code %TEST_RC%).
    exit /b %TEST_RC%
)
echo [+] Tests passed.

:end
exit /b 0
