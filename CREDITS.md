# Credits

* The player supplied the hand-authored pose data in Assets/motions.json and the reference pack. The data is included for their local build. No redistribution license was supplied.
* Swift generates the rackets and net and animates the Blender athletes and spectators. The icon, materials and synthesized audio are generated locally with materials.py. It uses Pillow, NumPy and installed fonts for rasterized venue lettering. No font files are included.
* AppKit and SceneKit are provided by macOS. No third-party game code, game-engine installation, purchased assets or extracted sports-game files are required.

## Grass court revision

Anatomy, garment helper topology, default joint positions, body shape targets and skin weights come from the MakeHuman community. Their core assets are CC0. Original credits include Manuel Bastioni, Data Collection AB, Joel Palmius and Jonas Hauquier. See the headers in Art/Base and the [asset licensing statement](https://static.makehumancommunity.org/about/license.html).

* [HM08 mesh](https://github.com/makehumancommunity/makehuman/blob/master/makehuman/data/3dobjs/base.obj)
* [Male body shapes](https://github.com/makehumancommunity/makehuman/tree/master/makehuman/data/targets/macrodetails)
* [Default skeleton and weights](https://github.com/makehumancommunity/makehuman/tree/master/makehuman/data/rigs)

The game uses no MakeHuman application code. Blender generates the dressed models from the local files. Hairstyles, uniforms and shoes are original mesh work. Grass direction, cut and surface wear reference [Wimbledon's grounds information](https://www.wimbledon.com/en_GB/about/grass_courts.html). No stadium model was imported.

## Lighting and sound

The lighting study used [Afterlight](https://afterlight-piscine-des-ormes.openai.chatgpt.site) as a visual reference for directional sunlight, surface reflections and haze. No scene assets or code were imported from that site. Art/light.py generates the sky probe, baked light contribution, surface normals, roughness and wisp textures. Art/sound.py synthesizes the impacts, steps, rain, crowd and applause. AVAudioEnvironmentNode spatializes mono sounds. No recordings from commercial games were used.

The brief wrist prediction model uses [THETIS](https://github.com/THETIS-dataset/dataset), Gourgari, Goudelis, Karpouzis and Kollias (2013). See [training notes](Training/README.md) for citation, methods and evaluation. The phone pose follows the [W3C device orientation convention](https://www.w3.org/TR/2024/WD-orientation-event-20240122/).
