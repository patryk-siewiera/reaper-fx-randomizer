# REAPER FX Randomizer

A simple, built-in UI tool for REAPER to randomize FX parameters without external libraries.

![demo.gif](demo.gif)
---

## Features

- Select an FX on the current track and randomize its parameters.
- Automatic FX list refresh when clicking the dropdown.
- Offline/Online reset: briefly sets all FX offline, then back online, with randomization performed afterward.
- Editable comma-separated ignore lists:
    - Partial-match ignore
    - Exact-match ignore
- Option to randomize **ONLY** specific parameters from an exact-match list.
- Toggleable Dark Mode.
- Console logging for detailed feedback.

---

## Installation

1. Open REAPER.
2. Go to **Actions → Show Action List → ReaScript → Load**.
3. Select the script and click **Run**.

---

## Usage

1. Select the track you want to randomize FX on.
2. In the UI:
    - Choose an FX from the dropdown list.
    - (Optional) Enable **Offline/Online reset** to refresh all FX before randomization.
    - (Optional) Enable **Console logging** to see parameter changes.
    - Toggle **Randomize ONLY mode** to randomize parameters from a specific list.
    - Edit **Partial** or **Exact** ignore lists if needed.
    - Adjust **Dark Mode** for your preference.
3. Click **Randomize Now** to apply random values to the eligible parameters.

---

## Configuration

- **Default Dark Mode:** `true`
- **Default Randomize ONLY parameters:** `Threshold, Dry`
- **Default Partial-match ignore list:** `Mix, Volume, Output, Preset, Delta, Section, Dry`
- **Default Exact-match ignore list:** `Wet, Bypass, Input Gain, Delta Solo`

**All these defaults can be modified in the top section of the Lua script for customization.**

---

## Notes

- Only parameters that are not in the ignore lists (or that match the “Only” list if enabled) are randomized.
- MIDI parameters are automatically skipped.
- The script uses REAPER’s built-in UI (`gfx`) and does **not** require external libraries.

---

## License

Free to use and modify. Attribution appreciated.
