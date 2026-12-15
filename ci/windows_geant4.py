"""Build the Windows x64 SDK and a double-clickable Geant4 B1 example."""

import os
from pathlib import Path
import shutil
from subprocess import run


def build(source, directory, target, *options):
    run(["cmake", "-S", source, "-B", directory, "-G", "Ninja",
         "-DCMAKE_BUILD_TYPE=Release", *options], check=True)
    run(["cmake", "--build", directory, "--parallel", "4", "--target", target], check=True)


def launchers(package):
    (package / "setup.bat").write_text(r"""@echo off
set "PATH=%~dp0bin;%PATH%"
set "GEANT4_DATA_DIR=%~dp0share\Geant4\data"
set "CMAKE_PREFIX_PATH=%~dp0;%CMAKE_PREFIX_PATH%"
""")
    (package / "setup.ps1").write_text(r"""$env:PATH = "$PSScriptRoot\bin;$env:PATH"
$env:GEANT4_DATA_DIR = "$PSScriptRoot\share\Geant4\data"
$env:CMAKE_PREFIX_PATH = "$PSScriptRoot;$env:CMAKE_PREFIX_PATH"
""")
    (package / "B1.bat").write_text(r"""@echo off
setlocal
call "%~dp0setup.bat"
pushd "%~dp0bin" || exit /b 1
exampleB1.exe %*
set "result=%errorlevel%"
popd
exit /b %result%
""")
    (package / "bin/smoke.mac").write_text("/run/numberOfThreads 2\n/run/initialize\n/run/beamOn 5\n")


def main():
    source = Path("g4")
    package = Path("package").resolve()
    binary = package / "bin"
    xerces = Path("deps/x64-windows")
    qt = Path(os.environ["QT_ROOT_DIR"])
    # Keep the installation independent of the runner's vcpkg tree.
    for directory in ("bin", "include", "lib", "share"):
        shutil.copytree(xerces / directory, package / directory)

    prefixes = f"-DCMAKE_PREFIX_PATH={package.as_posix()};{qt.as_posix()}"
    build(source, "build", "install", prefixes, f"-DCMAKE_INSTALL_PREFIX={package.as_posix()}",
          "-DBUILD_SHARED_LIBS=ON", "-DGEANT4_BUILD_MULTITHREADED=ON",
          "-DGEANT4_USE_QT=ON", "-DGEANT4_USE_QT_QT6=ON", "-DGEANT4_USE_OPENGL_WIN32=ON",
          "-DGEANT4_USE_GDML=ON", "-DGEANT4_INSTALL_DATA=ON",
          "-DGEANT4_USE_SYSTEM_EXPAT=OFF", "-DGEANT4_USE_SYSTEM_ZLIB=OFF")

    example = source / "examples/basic/B1"
    build(example, "b1-build", "exampleB1", prefixes)
    executable = binary / "exampleB1.exe"
    shutil.copy2("b1-build/exampleB1.exe", executable)
    for macro in example.glob("*.mac"):
        shutil.copy2(macro, binary)

    # B1 links Qt indirectly through the Geant4 interface and visualization DLLs.
    run([qt / "bin/windeployqt.exe", "--release", "--compiler-runtime", "--dir", binary,
         binary / "G4interfaces.dll", binary / "G4OpenGL.dll"], check=True)
    for item in ("platforms/qwindows.dll", "Qt6Widgets.dll", "G4run.dll"):
        if not (binary / item).is_file():
            raise FileNotFoundError(binary / item)
    if not any((package / "share/Geant4/data").iterdir()):
        raise RuntimeError("Missing Geant4 physics datasets")
    shutil.copy2(source / "LICENSE", package / "Geant4-LICENSE.txt")
    (package / "README.txt").write_text(
        "Extract the entire archive and open B1.bat for the Qt example.\n"
        "Run B1.bat smoke.mac for a five-event batch test.\n"
        "For development, run setup.bat in cmd or .\\setup.ps1 in PowerShell.\n"
        "Use MSVC x64 and install the matching Qt 6.8.3 development kit for CMake.\n"
    )
    launchers(package)


if __name__ == "__main__":
    main()
