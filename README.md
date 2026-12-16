# Godot iOS Simulator Templates

Godot 4 iOS export templates which run on the iOS simulator on Apple silicon Macs, with the Metal renderer.

Used by [ShipThis](https://shipth.is).

## Credits

Metal support for the iOS simulator comes from [Xibbon's Godot fork](https://github.com/xibbon/godot). The commits used here are by James Clancey and Miguel de Icaza. We took only the simulator changes and applied them to the official Godot releases. Thanks to them for doing the hard part.

Each commit keeps its original author, and the message has the hash of the commit it came from.

## Why does this repo exist?

The official Godot templates don't have an arm64 library for the simulator, so on an Apple silicon Mac the build fails with a missing `_main`.

You can build one from the Godot source, but Godot turns Metal off for the simulator. Metal is the default on iOS, so a game then crashes when it starts, unless it uses the Compatibility renderer. Vulkan doesn't work there either.

## What's changed

Each version branch is the official Godot release plus a few commits. They:

- stop the build from turning Metal off for the simulator
- leave out MetalFX, which the simulator doesn't have
- work around the limits of the simulator's GPU
- stop the link from failing on two Metal symbols which the simulator SDK doesn't have

Nothing else is changed.

## Versions

| Godot | Branch | Status |
|-------|--------|--------|
| 4.6.3 | `4.6.3-simulator` | Testing. Games start, some 3D scenes draw wrong |
| 4.7.2 | `4.7.2-simulator` | Testing. Games start, some 3D scenes draw wrong |
| 4.8 | `4.8-simulator` | Testing. Games start, some 3D scenes draw wrong |

To see the changes:

```
git fetch https://github.com/godotengine/godot.git tag 4.7.2-stable
git diff 4.7.2-stable origin/4.7.2-simulator
```

## How to build

On a Mac with Xcode and scons (and the .NET SDK for mono):

```
./build.sh 4.7.2 standard
./test.sh 4.7.2 standard

./build.sh 4.7.2 mono
./test.sh 4.7.2 mono

./package.sh 4.7.2
```

- `build.sh` builds the template
- `test.sh` exports a small game with it, and links the game in Xcode
- `package.sh` adds the licence and checksums

The GitHub workflow runs the same scripts. Start it by hand from the Actions tab.

The files go to `work/out/<version>-<commit>/`:

| File | What |
|------|------|
| `ios.simulator.zip` | The template |
| `ios.simulator.mono.zip` | The same for .NET |
| `LICENSE.txt` | The Godot licence |
| `SHA256SUMS` | Checksums |
| `build-info.txt` | Commit, Xcode version, build date |

## How to use

Use the template in place of `ios.zip` in Godot's export templates folder, for simulator builds only. It has no library for real devices, so keep the official `ios.zip` for those.

## Licence

MIT, the same as Godot. See [LICENSE.txt](LICENSE.txt).
