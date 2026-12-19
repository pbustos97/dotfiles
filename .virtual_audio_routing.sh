#!/bin/sh

# Check if the sinks are not present (using grep to search the current sink list)
if ! pactl list sinks short | grep -q "DiscordSink"; then
    
    # Create modules
    # These create virtual "buckets" for your audio to sit in
    pactl load-module module-null-sink sink_name=DiscordSink
    pactl load-module module-null-sink sink_name=DesktopSink

    # Load modules
    # These loop the audio from the virtual sinks to your physical Yamaha UR12
    pactl load-module module-loopback source=DiscordSink.monitor sink=alsa_output.usb-Yamaha_Corporation_Steinberg_UR12-00.analog-stereo
    pactl load-module module-loopback source=DesktopSink.monitor sink=alsa_output.usb-Yamaha_Corporation_Steinberg_UR12-00.analog-stereo

    # Set the default sink
    # This ensures your system audio defaults to the DesktopSink
    pactl set-default-sink DesktopSink
else
    echo "Discord and Desktop Sinks already configured."
fi

if ! pactl list sinks short | grep -q "BrowserSink"; then
    pactl load-module module-null-sink sink_name=BrowserSink
    pactl load-module module-loopback source=BrowserSink.monitor sink=alsa_output.usb-Yamaha_Corporation_Steinberg_UR12-00.analog-stereo

else
    # "nothing" - The sinks already exist, so we exit quietly to avoid duplicates
    echo "Browser sink is already configured."
fi

if ! pactl list sinks short | grep -q "SpotifySink"; then
    pactl load-module module-null-sink sink_name=SpotifySink
    pactl load-module module-loopback source=SpotifySink.monitor sink=alsa_output.usb-Yamaha_Corporation_Steinberg_UR12-00.analog-stereo

else
    # "nothing" - The sinks already exist, so we exit quietly to avoid duplicates
    echo "Spotify sink is already configured."
fi

# Discord virtual microphone - one remap source fed from the UR12 input.
# Idempotent: unload any duplicate DiscordVirtualMic modules and only load one
# when the source does not exist yet.
discord_mic_modules=$(pactl list modules short | awk '$2 == "module-remap-source" && index($0, "source_name=DiscordVirtualMic") { print $1 }')
if ! pactl list sources short | awk '$2 == "DiscordVirtualMic" { found=1 } END { exit !found }'; then
    for id in $discord_mic_modules; do
        pactl unload-module "$id"
    done
    pactl load-module module-remap-source \
        master="alsa_input.usb-Yamaha_Corporation_Steinberg_UR12-00.analog-stereo" \
        source_name=DiscordVirtualMic \
        source_properties=device.description=DiscordVirtualMic
else
    # Keep exactly one module; unload any duplicates beyond the first.
    keep=1
    for id in $discord_mic_modules; do
        if [ "$keep" -eq 1 ]; then
            keep=0
        else
            pactl unload-module "$id"
        fi
    done
    echo "Discord virtual mic is already configured."
fi
