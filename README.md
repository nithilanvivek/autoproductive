# AutoProductive for macOS

AutoProductive combines configurable automations with productivity tools for macOS. Create workflows using triggers and actions, and choose which optional tools and actions to install.

Download and learn more at [nithi.land](https://nithi.land/projects/autoproductive/). The [privacy policy](https://nithi.land/privacy/autoproductive/) describes local data, permissions, updates and optional problem reports.

## Feature downloads in 1.2

When you add or remove features, AutoProductive first requests the signed catalog and the required packages from [GitHub Releases](https://github.com/nithilanvivek/autoproductive/releases/tag/features-1.0-release). If GitHub times out, returns an error or sends a file that fails verification, AutoProductive shows a message and switches to nithi.land for the rest of that change. It tries GitHub again the next time you open feature management.

Both sources use the same signed catalog for your Mac’s processor. The app checks package sizes and SHA-256 digests and tests the selected components before switching to the new selection. Cancelling a download or losing both sources leaves your earlier selection in place.

## Previous release (1.1)

The [VirusTotal report for the AutoProductive 1.1 DMG](https://www.virustotal.com/gui/file/b710f32c22ecedb58d3aa60de609f2d5d804d449498cdc9b2f435c806327f71e?nocache=1) corresponds to the [1.1 release download](https://github.com/nithilanvivek/autoproductive/releases/tag/v1.1).

SHA-256: `b710f32c22ecedb58d3aa60de609f2d5d804d449498cdc9b2f435c806327f71e`

On macOS, compare the download's checksum with the value above by running:

```sh
shasum -a 256 ~/Downloads/AutoProductive-1.1.dmg
```

## See AutoProductive in action

### Open an app by typing it anywhere
![Opening an app by typing its trigger phrase](docs/demonstrations/example-1.gif)

### Text expansion
![Expanding text while writing an event record](docs/demonstrations/example-2.gif)

### Switching browser windows
![Switching between browser windows](docs/demonstrations/example-3.gif)

### Cmd + X in Finder
![Cutting and moving a file with Cmd + X in Finder](docs/demonstrations/example-4.gif)

### Audio Mixer
![Adjusting app volumes in Audio Mixer](docs/demonstrations/example-5.gif)

### File Bucket
![Dragging a file into File Bucket](docs/demonstrations/example-6.gif)

## Build

Open `AutoProductive.xcodeproj` in Xcode on macOS and build the AutoProductive scheme. The app targets macOS 14 or later. Development signing requires your own Apple development identity. Optional feature packages and updates require release catalogues signed with the corresponding update key; the private key is not included.

## License

AutoProductive source is licensed under the [MIT License](LICENSE). The bundled Sparkle framework is distributed under its own license in [Vendor/Sparkle-LICENSE](Vendor/Sparkle-LICENSE).
