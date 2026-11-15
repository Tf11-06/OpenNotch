# Third-party notices

OpenNotch is MIT licensed (see [LICENSE](LICENSE)). It includes the following third-party software.

## mediaremote-adapter

- Source: https://github.com/ungive/mediaremote-adapter, vendored at commit `73f14ab1568371e6e3c44063f21c34c5e2712c4d` in [`Vendor/mediaremote-adapter`](Vendor/mediaremote-adapter)
- License: BSD 3-Clause, full text in [`Vendor/mediaremote-adapter/LICENSE`](Vendor/mediaremote-adapter/LICENSE)
- Use: built into a separate helper framework and Perl script that read macOS Now Playing information. It isn't linked into the OpenNotch executable. It calls Apple's private MediaRemote framework, so Now Playing from other apps can stop working after a macOS update until the adapter is updated.

`scripts/build.sh` copies this notice and the license text into `OpenNotch.app/Contents/Resources/Licenses/`, as the BSD 3-Clause license requires for binary distributions.

## Data services

These aren't bundled code, but OpenNotch talks to them when you use the matching feature: [Open-Meteo](https://open-meteo.com) (weather, CC BY 4.0 data), [LRCLIB](https://lrclib.net) (lyrics, off by default), and the GitHub releases API (update checks, off by default).
