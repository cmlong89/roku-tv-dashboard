# Home dashboard for Roku and Home Assistant

This puts a Home Assistant dashboard on a Roku: lights, shades, doors, a camera, weather, calendars, a map and app buttons. It can also act as the Roku's home screen and show live video when the doorbell rings.

![The dashboard with made-up values](preview.png)

To start, choose **Code > Download ZIP** on this page and unzip it. You fill in one settings file, run one command, then install the result on your Roku.

**Tested on one Roku only.** The dashboard was built and used on a Roku Streambar Pro. This version, which reads a settings file, has been checked on a computer but not yet on a TV.

## What you need

- A Roku and a computer on the same network, with Python 3.8 or later on the computer.
- Home Assistant, with your Roku already added through its Roku integration.
- An administrator account in Home Assistant. The app reads its data in a way that other accounts can't use.

## 1. Fill in the settings

Open `settings.json` in a text editor and replace every `example` name with your own. To find your names, look in Home Assistant under **Settings > Devices & services > Entities**.

To leave a section off the screen, empty it: `[]` for a list, or `""` for a single name. Leave the quotes, commas and brackets as they are.

| Setting | What to enter |
| --- | --- |
| `home_assistant_url` | The address you open Home Assistant with, with nothing after the port. If it starts with `https`, it needs a certificate that browsers accept without a warning. |
| `title` | The name at the top of the screen, up to 16 characters. |
| `roku` | Your Roku's media player. `home_screen_name` is what its "active app" sensor says while Roku's own home screen is showing. |
| `camera` | One camera. `ring` is the doorbell's event or binary sensor, or `""` if it isn't a doorbell. See the battery note below for `picture`. |
| `weather`, `people`, `calendars` | One weather entity, up to 3 people and up to 10 calendars. |
| `notes` | Up to 6 entities whose text shows in the bottom left panel. |
| `quick_actions` | Up to 6 buttons. Each runs a Home Assistant action, such as `light.turn_off`, on the entities you list. |
| `lights` | Up to 8 on/off buttons, for lights, switches, fans or input booleans. |
| `shades` | Up to 4 covers. Selecting one opens or closes it straight away. |
| `apps` | Up to 4 app buttons. `source` must match the media player's `source_list`, which you can see under **Developer tools > States**. |
| `doors` | Up to 10 door sensors, covers or locks. These only show their status. |
| `now_playing` | Up to 3 rooms. `players` can list extra media players, such as Plex, that know the title. |
| `voice` | Set `enabled` to `true` for a talk button. It needs a Roku voice remote and a speech-to-text service in Home Assistant, such as Home Assistant Cloud. |

**Battery cameras:** with `picture` left as `""`, the app asks for a new picture every minute, which may drain a battery. Use an `image` entity that holds the last event if your camera has one, or set `picture` to `false` for live video only.

If the Roku's sensor or remote doesn't share the media player's name, add `active_app_sensor` or `remote` under `roku`.

## 2. Build it

In this folder, run:

```
python3 build.py
```

On Windows, use `py build.py`. If something in the settings is wrong, it tells you what to fix. The results go in the `output` folder.

## 3. Install the app on the Roku

1. On the Roku remote, press Home three times, Up twice, then Right, Left, Right, Left, Right.
2. Write down the web address on the screen. Turn on the installer, review Roku's developer agreement and set a password. The Roku restarts. ([Roku's guide](https://developer.roku.com/dev/docs/developer-setup))
3. On the computer, open that address and sign in as `rokudev` with that password.
4. Upload `output/roku-app.zip` and install it. Don't upload the zip you downloaded from GitHub.
5. In Home Assistant, click your name, open **Security** and create a long-lived access token. Enter it on the TV when the app asks. The keyboard in the Roku phone app makes this easier.

The dashboard works now, except for video and the ROKU HOME button. A Roku holds only one app installed this way, so this replaces any other.

**Keep the token private.** It gives full access to your Home Assistant. It is stored on the Roku, not in these files. With an `http` address it crosses your home network unencrypted.

## 4. Set up Home Assistant

1. **Camera video:** in **Settings > Devices & services > Roku**, open your Roku's options and set the Play Media Roku Application ID to `dev`. The default is `15985`.
2. **ROKU HOME button:** create a script, choose **Edit in YAML** and paste `1-roku-home-script.yaml`. Check that its entity ID is your media player's name followed by `_show_roku_home`, such as `script.living_room_tv_show_roku_home`.
3. **Dashboard as the home screen (optional):** first go to **Settings > System > Control other devices (CEC)** on the Roku and turn off **1-Touch Play**, or the automation can turn your TV on by itself. Then create an automation from `2-home-screen-automation.yaml`. The ROKU HOME button pauses it for about 5 minutes.
4. **Video when the doorbell rings (optional):** create an automation from `3-doorbell-automation.yaml`. It doesn't interrupt other apps. The file is only made if you set `ring`.

A TV with Roku built in may not have the 1-Touch Play setting. Test turning it off and on before you rely on the home screen automation.

## Good to know

- **Stars:** press `*` for a starscape. It also starts after 3 minutes without a button press.
- **Garage:** spoken garage commands are refused unless you set `allow_garage_commands` to `true`. Covers and locks under `doors` can't be operated from the screen.
- **Map:** the pictures come from the US Geological Survey, so detail outside the United States is limited. The Roku asks its server for the map squares around the people shown.
- **Your settings are private:** don't post your filled-in `settings.json`. It shows your address and device names.
- **Changes:** edit `settings.json`, build again and upload the new `roku-app.zip`.
- **A second Roku:** copy `settings.json`, change the Roku's name, then run `python3 build.py second.json output-second`.

| Problem | What to do |
| --- | --- |
| "CAN'T REACH HOME ASSISTANT" | Check `home_assistant_url` from another device on the same network. |
| The app asks for a token again | Create a new token and enter it. |
| A button does nothing | Check its entity or app name in Home Assistant. |
| Live video doesn't open | Check that the application ID in step 4 is still `dev`. |
| The TV turns on by itself | Turn off 1-Touch Play, or turn off the home screen automation. |

**To undo it all,** delete the two automations and the script, set the application ID back to `15985`, delete the app from the Roku and delete the token in Home Assistant.

## License

MIT, in `LICENSE`. The Antonio font has its own license, in `app/fonts/OFL.txt`.
