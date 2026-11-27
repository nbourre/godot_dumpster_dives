# Godot-Android-Sensor-Tester — Résumé pour la prochaine session

Dernière mise à jour : 2026-11-27. Godot 4.6.3 (via Godot Launcher).

## État actuel

Application Android qui affiche et analyse les capteurs du téléphone :

- Valeurs en direct : accéléromètre (avec filtre passe-bas optionnel), magnétomètre, gyroscope, gravité.
- Graphique défilant des axes X/Y/Z de l'accéléromètre (5 dernières secondes).
- Spectrogramme des vibrations (FFT 128 points, canal sélectionnable : `accel_mag`, `accel_x`, `accel_y`, `accel_z`).
- Enregistrement CSV de tous les canaux (bouton « Start recording »).

Vérifié sur macOS seulement (aucun test sur appareil) :

- Le projet se lance sans erreur.
- La FFT est correcte : pour un sinus de 10 Hz, le pic sort à 10,16 Hz.
- L'enregistreur produit un CSV valide.
- Le graphique et le spectrogramme s'affichent correctement avec des données simulées via `Input.set_accelerometer()`.

## Architecture

| Fichier | Rôle |
|---|---|
| `scripts/core/sensor_hub.gd` | Autoload `SensorHub`. Échantillonne tous les canaux à 50 Hz (tick physique), garde 30 s d'historique par canal, émet `sampled(time_s, values)`. Ajouter un capteur = une ligne `register_vector()` / `register_scalar()` dans `_ready()`. |
| `scripts/core/ring_buffer.gd` | `RingBuffer` : historique circulaire de floats. |
| `scripts/core/fft.gd` | `FFT` : FFT radix-2 + `amplitude_spectrum()` (retrait de la moyenne, fenêtre de Hann). |
| `scripts/core/data_recorder.gd` | `DataRecorder` : écrit chaque échantillon en CSV. Android : essaie `Documents/SensorTester`, sinon `user://recordings`. |
| `scripts/ui/line_graph.gd` | `LineGraph` : courbe défilante, canaux et couleurs configurables dans l'inspecteur. |
| `scripts/ui/spectrogram.gd` | `Spectrogram` : spectrogramme défilant d'un canal. |
| `scripts/world.gd`, `scenes/world.tscn` | Écran principal (racine `Control` plein écran + `ScrollContainer`). Accès aux nœuds par noms uniques (`%AccX`, …). |
| `scripts/label_n_text.gd`, `scenes/label_n_text.tscn` | Ligne « nom : valeur » (un `Label`, non éditable). |

Ids des canaux : `accel_x/y/z`, `accel_mag`, `gyro_x/y/z`, `grav_x/y/z`, `mag_x/y/z`.

Le filtre passe-bas s'applique seulement aux valeurs affichées. Le graphique, le spectrogramme et le CSV utilisent les données brutes.

## À faire sur le PC avec l'environnement Android

1. Ouvrir le projet dans l'éditeur 4.6.3. L'éditeur génère alors les fichiers `.uid` des nouveaux scripts. Les commiter.
2. Installer les modèles d'export 4.6.3 (Éditeur > Gérer les modèles d'export).
3. Vérifier les réglages de l'éditeur : chemin du JDK 17 (`export/android/java_sdk_path`) et du SDK Android.
4. Créer un preset d'export Android (Projet > Exporter). `export_presets.cfg` est ignoré par git, il faut donc le recréer sur chaque machine.
5. Tester sur l'appareil :
   - Les valeurs bougent pour les 4 capteurs. Un magnétomètre à (0,0,0) peut simplement signifier que l'appareil n'en a pas.
   - Le graphique défile.
   - Le spectrogramme réagit à une vibration (taper sur la table, poser le téléphone sur une machine à laver, etc.).
   - Enregistrer quelques secondes, noter le chemin affiché, puis récupérer le fichier :
     - si le fichier est dans `Documents/SensorTester` : `adb pull /storage/emulated/0/Documents/SensorTester/`
     - si le fichier est dans le dossier privé (`user://`) : `adb shell run-as <package> ls files/recordings` (build debug seulement)
6. Corriger ce qui ne marche pas, notamment l'écriture dans `Documents` (scoped storage, Android 11+), qui n'est pas testée.

## Limite connue : fréquence d'échantillonnage

Godot lit les capteurs Android avec `SENSOR_DELAY_GAME`, soit environ 50 Hz. Le spectrogramme est donc limité à environ 25 Hz (Nyquist). Monter `physics_ticks_per_second` ne fait que répéter les mêmes valeurs.

Piste pour aller plus haut (pas commencée, décision reportée) :

- Plugin Android v2 en Kotlin :
  - enregistre son propre `SensorEventListener` avec `samplingPeriodUs = 0` ;
  - met en tampon chaque mesure avec `event.timestamp` ;
  - expose un `drain(channel) -> PackedFloat32Array` appelé une fois par frame.
- Permission `HIGH_SAMPLING_RATE_SENSORS` requise au-dessus de 200 Hz (Android 12+, API 31).
- Export avec le build Gradle (`gradle_build/use_gradle_build = true`).
- Adapter `SensorHub` :
  - recevoir les lots du plugin (avec les vrais horodatages) au lieu d'échantillonner sur le tick physique ;
  - mesurer le taux réel ;
  - rééchantillonner à pas fixe avant la FFT ;
  - garder la lecture via `Input` comme repli sur desktop.
- Monter la FFT à 512 ou 1024 points.
- Attendu : environ 200–500 Hz pour l'accéléromètre et le gyroscope selon l'appareil (voir `Sensor.getMinDelay()`).
