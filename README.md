# Spotify Mouse Controls

Tilt your mouse wheel right to skip to the next Spotify track, or left to go back. Spotify can stay in the background. The helper listens for the configured mouse input and leaves regular scrolling and trackpad gestures available. A held tilt triggers one command.

## Mouse compatibility

The **HP 480 Comfort Bluetooth Mouse** has a built-in profile tested on macOS 26.5.2 on Apple silicon. Other mice can learn a profile when both directions reach macOS as standard horizontal scroll signals or distinct mouse buttons numbered 4 or higher. Each profile saves the direction mapping and the repeat timing for that mouse connection.

| Model or family | Status |
| --- | --- |
| [HP 480 Comfort Bluetooth Mouse](https://h20195.www2.hp.com/v2/getpdf.aspx/c08984100.pdf) | Tested over Bluetooth |
| [HP 935 Creator Wireless Mouse](https://h20195.www2.hp.com/v2/getpdf.aspx/4AA7-9760ENW.pdf#page=2) | Vendor documents left and right tilt. Try calibration. |
| [Logitech M705 Marathon](https://www.logitech.com/en-us/shop/p/m705-wireless-mouse.910-001935), [M720 Triathlon](https://support.logi.com/hc/tr/articles/360023302794-M720-Triathlon-Technical-Specifications) | Vendor documents wheel tilt. Try calibration. |
| [Logitech M500s](https://support.logi.com/hc/de/articles/26151708701335-Specification-Corded-Mouse-M500s), [MX Anywhere 2S](https://support.logi.com/hc/zh-tw/articles/360023300134-Getting-Started-MX-Anywhere-2S) | Vendor documents wheel tilt. Try calibration. |
| [Logitech G502 HERO](https://www.logitech.com/assets/65517/2/g502-hero.pdf), [G502 LIGHTSPEED](https://www.logitech.com/assets/65648/2/g502-lightspeed.pdf), [G502 X wired](https://www.logitech.com/assets/66240/2/g502-x-corded-gaming-mice-artanis.pdf), [G502 X LIGHTSPEED and PLUS](https://www.logitech.com/content/dam/support/g-mice/g502-x-plus-and-g502-x-lightspeed/user-manual/g502-x-plus-and-g502-x-lightspeed-web-qsg-emea.pdf) | Vendor documents left and right tilt. Try calibration. |
| [Razer Basilisk V3](https://www.razer.com/gaming-mice/razer-basilisk-v3), [Basilisk V3 Pro and Pro 35K](https://www.razer.com/gaming-mice/razer-basilisk-v3-pro-35k), [Naga V2 Pro](https://mysupport.razer.com/app/answers/detail/a_id/6292) | Vendor documents wheel tilt. Try calibration. |
| [Microsoft Sculpt Ergonomic](https://download.microsoft.com/documents/uk/hardware/msuk_primary_hw_brochure_2014_v5_single_page_high_res.pdf#page=5), [Sculpt Comfort](https://download.microsoft.com/download/A/E/B/AEB70318-6FE3-48C7-863B-5BFB3BED1FD4/TDS_SculptComfortMouse.pdf) | Vendor documents wheel tilt. Try calibration. |

The vendor links confirm the physical controls. The HP is the only model tested with this helper. Firmware, wireless receivers and vendor profiles can change the signals macOS receives. If a tilt is assigned to a keyboard shortcut or macro, set it to horizontal left or right scroll in the mouse software, then calibrate again. Learn a new profile if you switch between Bluetooth and a receiver and the old profile stops responding.

## Build and run

You need macOS, the Spotify desktop app, and the Xcode Command Line Tools.

```sh
git clone https://github.com/anthonyb531/spotify-mouse-controls.git
cd spotify-mouse-controls
make
```

Open the helper in Terminal. If macOS denies mouse access, enable Terminal under **System Settings → Privacy & Security → Input Monitoring**, quit and reopen Terminal if prompted, then run the command again.

```sh
"build/Spotify Mouse Controls.app/Contents/MacOS/spotify-mouse"
```

Start playback in Spotify and tilt the wheel. Choose **Allow** if macOS asks to let the helper control Spotify. The helper sends local commands to the running Spotify app. It does not need your Spotify credentials or a Web API key. Press Control+C in Terminal to stop.

## Learn another mouse

Stop the helper first, then run:

```sh
"build/Spotify Mouse Controls.app/Contents/MacOS/spotify-mouse" --learn
```

For each direction, press Return, hold the wheel sideways for about four seconds, and release it. Keep the mouse still during each capture apart from the wheel tilt. Start the helper again after the profile is saved. To see the mapped actions without changing tracks, run it with `--dry-run`.

## Remove the local build

Stop the helper and run `make clean` from the repository directory. To remove learned profiles, delete `~/Library/Application Support/Spotify Mouse Controls/Profiles.plist`. You can also remove any permissions you granted under Input Monitoring or Automation.

This repository contains source code and local build instructions. Spotify, HP, Logitech and Razer are the names of the apps and devices this project refers to.
