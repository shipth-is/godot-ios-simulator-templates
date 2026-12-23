# Godot iOS Simulator Templates <a href="https://shipth.is/?ref=github_ios_simulator_templates"><img src="docs/assets/st.png" align="right" height="80" alt="ShipThis" /></a>

Godot 4 export templates for the iOS simulator on Apple silicon Macs. They use Metal.

The official Godot templates have no arm64 library for the simulator. On an Apple silicon Mac, the Xcode build stops with an undefined `_main` symbol.

[ShipThis](https://shipth.is/?ref=github_ios_simulator_templates) uses these templates to run Godot games in the simulator.

## Download

Download the release for your exact Godot version:

| Godot | Release | Minimum iOS |
|-------|---------|-------------|
| 4.8 | [4.8-88de9ed50](https://github.com/shipth-is/godot-ios-simulator-templates/releases/tag/4.8-88de9ed50) | 15 |
| 4.7.2 | [4.7.2-7ee3aeadd-xcode26.1.1](https://github.com/shipth-is/godot-ios-simulator-templates/releases/tag/4.7.2-7ee3aeadd-xcode26.1.1) | 14 |
| 4.6.3 | [4.6.3-02ea68c4d-xcode26.1.1](https://github.com/shipth-is/godot-ios-simulator-templates/releases/tag/4.6.3-02ea68c4d-xcode26.1.1) | 14 |

Each release has two templates:

- `ios.simulator.zip` for the standard editor
- `ios.simulator.mono.zip` for the .NET editor (C#)

Do not unzip them.

## How to use

1. In Godot, open **Project > Export** and add an iOS preset for the simulator.
2. Turn on **Advanced Options**.
3. Set **Custom Template > Debug** and **Release** to the zip file.
4. Turn on **Application > Export Project Only**.
5. Set **App Store Team ID** and **Bundle Identifier**. The simulator does not check the Team ID, so `ABCDE12345` works.
6. Export the project and open the `.xcodeproj` file in Xcode.
7. Select a simulator and run the game.

> [!WARNING]
> These templates do not work on a real device. Use a different preset, with the official template, for device builds.

## Limits

- The simulator must be arm64, so these templates do not work on Intel Macs.
- Vulkan is not included.
- The Mobile renderer shows a maximum of 2 lightmaps at the same time. The usual maximum is 8.
- MetalFX upscaling is not available.
- The 4.8 template has no screen reader support (AccessKit).
- iOS plugins need an arm64 simulator library too.

We test 3D scenes and a C# game on iOS 26.1, and on iOS 26.4 in a macOS virtual machine.

- **Mobile and Forward+** draw our 18 test scenes correctly.
- **Compatibility** runs, but the simulator draws OpenGL on the CPU ("Apple Software Renderer"). Our test scenes take about 10 times longer than with Forward+. The simulator also drops some large triangles, so a floor made of one large plane can be missing. A subdivided plane draws correctly. On a real device, OpenGL runs on the GPU.

## What is different from Godot

Each version has a branch, for example `4.7.2-simulator`. It is the official Godot release plus a few commits:

- Keep Metal on in simulator builds, and leave out MetalFX.
- Wait for the GPU in a way that works on the simulator. Without this, some meshes and textures are missing.
- Stay below the simulator's limits for textures, samplers and buffer alignment.
- Fix two missing Metal symbols when Xcode links the game (4.7.2 and 4.8).

To see the changes, run this in a clone of this repo:

```
git fetch https://github.com/godotengine/godot.git tag 4.7.2-stable
git diff 4.7.2-stable origin/4.7.2-simulator
```

## How to build

You need a Mac with Xcode and SCons. The C# template also needs the .NET SDK: version 8 for Godot 4.6 and 4.7, version 10 for Godot 4.8. Our releases use SCons 4.10.1. For Godot 4.6 and 4.7 they use Xcode 26.1.1. For Godot 4.8 they use Xcode 26.4.1.

Do not use a newer Xcode for Godot 4.6 and 4.7. With Xcode 26.4.1, games with the [Poing AdMob plugin](https://github.com/poingstudios/godot-admob-plugin) crash when they start.

1. Build the two templates:

   ```
   ./build.sh 4.7.2 standard
   ./build.sh 4.7.2 mono
   ```

2. Export a small game with each template and link it in Xcode. This does not run the game.

   ```
   ./test.sh 4.7.2 standard
   ./test.sh 4.7.2 mono
   ```

3. Add the licence, the checksums and the build information:

   ```
   ./package.sh 4.7.2
   ```

The files are in `work/out/<version>-<commit>/`.

## Credits

The Metal support for the simulator comes from [Xibbon's Godot fork](https://github.com/xibbon/godot), in commits by [James Clancey](https://github.com/Clancey) and [Miguel de Icaza](https://github.com/migueldeicaza). Thank you both.

The 4.7.2 branch also has a fix from Godot 4.8 by [Pāvels Nadtočajevs](https://github.com/bruvzg).

Each of their commits keeps its author, and the message has the original hash. The other commits are by ShipThis.

## Licence

MIT, the same as Godot. See [LICENSE.txt](LICENSE.txt).
