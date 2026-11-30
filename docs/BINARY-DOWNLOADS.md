# Binary downloads and automated builds

Download development binaries from:
https://github.com/Beliavsky/ffort/releases

Every push builds the interpreter on three GitHub-hosted runners. After all
three builds and smoke checks pass, a push to the repository's default branch
also publishes a new prerelease. Other branches have downloadable artifacts on
their Actions run. The workflow can also be started manually from the Actions tab.

| Download | Architecture | Build system |
| --- | --- | --- |
| `ffort-windows-x86_64.zip` | Windows Intel/AMD 64-bit | Windows Server 2022 |
| `ffort-linux-x86_64.tar.gz` | Linux Intel/AMD 64-bit | Ubuntu 22.04 |
| `ffort-macos-arm64.tar.gz` | macOS Apple Silicon | macOS 15 |

Linux x86 here means **x86-64**, not 32-bit x86. These builds use GNU Fortran 14
and FPM 0.13.0 with the release profile. The downloads contain `ffort.exe` on
Windows and `ffort` on Linux/macOS, license notices, a build identifier and these
instructions. Each archive has a separate SHA-256 checksum file.

## Runtime requirements

These are dynamically linked executables. GNU runtime libraries are not bundled;
having the matching libraries installed is necessary even though FPM and a
compiler are not needed to run the interpreter.

- **Windows:** install the GNU Fortran 14 MinGW-w64 toolchain (the build uses
  `fortran-lang/setup-fortran`) and put its `bin` directory on `PATH`. Keep its
  matching `libgfortran`, `libgcc`, `libquadmath` and threading DLLs available.
- **Linux:** use a glibc-based x86-64 system with glibc 2.35 or newer. On
  Ubuntu/Debian, install the runtime packages with
  `sudo apt-get install libgfortran5 libquadmath0 libgcc-s1`.
- **macOS:** use macOS 15 or newer on Apple Silicon and install the matching
  Homebrew runtime with `brew install gcc@14`. The executable uses the Homebrew
  library installation under `/opt/homebrew`. These builds are not notarized.

Extract the archive, then run `ffort --help` or `ffort program.f90`. In PowerShell,
use `.\ffort.exe`; on Linux/macOS, use `./ffort`. Running without a filename from
a terminal opens the REPL.

## Publication and validation

The workflow is `.github/workflows/binaries.yml`. GitHub Actions must be enabled
for the repository. Its publishing job requests `contents: write` using the
automatic `GITHUB_TOKEN`; no personal access token or extra secret is needed.
Organization policies may restrict that permission.

Each prerelease has a unique `build-RUN-ATTEMPT` tag pointing to the exact source
commit. Earlier downloads remain available. A failed platform build prevents
the release from being published, and the previous successful releases remain.

The packaged executable is checked with `--version`, `--help`, check-only and
batch execution of `examples/sum_squares.f90`, and a short REPL session. These
checks do not run the full native or differential regression suites. The first
GitHub run is needed to validate all three hosted build environments.
