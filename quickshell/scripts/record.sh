#!/bin/bash
# scripts/record.sh: a screen recording for the capture overlay's record mode (services/ui/capture/RecordService.qml),
# run in its own user unit (qs-record) so a Quickshell reload can't stop it. Usage and output: scripts/README.md.
#   record.sh run STATE TARGET [--region WxH+X+Y] [--gif] [--audio] [--mic]
# TARGET is a monitor name, or "region" with --region in global logical coordinates (as slurp prints them).
# SIGINT (systemctl --user kill --kill-whom=main -s INT qs-record) ends it: gpu-screen-recorder saves the video, the GIF
# is made from it with --gif, and the file is copied as a file:// uri, so pasting it into a chat uploads it. The state
# file ends at phase "done" (or "failed") with the result and a thumbnail: RecordService posts the notification and
# removes it, also after a Quickshell reload or restart.

DIR=$HOME/Videos/Recordings
THUMBS=$HOME/.cache/quickshell/capture  # under home: NotificationService only previews images there

run() {
    STATE=$1
    local target=$2 region="" gif=0 audio=0 mic=0 stamp out src=() args=() gsr
    result="" thumb="" seconds=0 error=""  # global: write_state reads them
    shift 2
    while (( $# )); do
        case $1 in
            --region) region=$2; shift ;;
            --gif)    gif=1 ;;
            --audio)  audio=1 ;;
            --mic)    mic=1 ;;
        esac
        shift
    done

    mkdir -p "$DIR" "${STATE%/*}"
    stamp=$(date '+%Y%m%d-%H%M%S')
    out=$DIR/$stamp.mp4
    # Gone if the script dies before its last state; kept once it's "done" or "failed" (RecordService removes it).
    trap 'rm -f -- "$STATE"' EXIT  # STATE is global: the trap runs after run() has returned

    # The state RecordService shows: phase (recording, converting, done, failed), when it started, what's recorded,
    # and at the end the result, its thumbnail, its length in seconds or what went wrong.
    write_state() {
        jq -n --arg phase "$1" --argjson started "$started" --arg file "$out" --arg target "$target" \
            --arg region "$region" --argjson gif "$gif" --argjson audio "$audio" --argjson mic "$mic" \
            --arg result "$result" --arg thumb "$thumb" --argjson seconds "$seconds" --arg error "$error" \
            '{phase: $phase, started: $started, file: $file, target: $target, region: $region, gif: ($gif == 1),
              audio: ($audio == 1), mic: ($mic == 1), result: $result, thumb: $thumb, seconds: $seconds,
              error: $error}' > "$STATE.tmp" && mv "$STATE.tmp" "$STATE"
    }

    finish() {  # finish PHASE: the last state, kept for RecordService
        write_state "$1"
        trap - EXIT
        exit 0
    }

    args=(-w "$target" -f 60 -c mp4 -cursor yes -o "$out")
    [[ $target == region ]] && args+=(-region "$region")
    (( audio )) && src+=(default_output)
    (( mic )) && src+=(default_input)
    (( ${#src[@]} )) && args+=(-a "$(IFS='|'; echo "${src[*]}")")  # one merged track

    started=$(date +%s%3N)
    write_state recording
    # Job control on: without it bash starts background jobs with SIGINT ignored, and the stop would never land.
    set -m
    gpu-screen-recorder "${args[@]}" &
    gsr=$!
    trap 'kill -INT $gsr 2>/dev/null' INT TERM
    # wait returns early when a trapped signal arrives; keep waiting until the recorder has saved.
    while kill -0 "$gsr" 2>/dev/null; do wait "$gsr"; done

    if [[ ! -s $out ]]; then
        error="gpu-screen-recorder saved nothing (journalctl --user -u qs-record)"
        finish failed
    fi
    result=$out
    seconds=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$out" 2>/dev/null | awk '{ printf "%d", $1 + 0.5 }')
    seconds=${seconds:-0}
    mkdir -p "$THUMBS"
    thumb=$THUMBS/$stamp.jpg
    ffmpeg -v error -y -i "$out" -frames:v 1 -vf "scale='min(640,iw)':-2" "$thumb" || thumb=""

    if (( gif )); then
        write_state converting
        # Two passes in one: a palette made from the clip, then the clip drawn with it (15 fps, at most 960 wide).
        if ffmpeg -v error -y -i "$out" -vf "fps=15,scale='min(960,iw)':-2:flags=lanczos,split[a][b];\
[a]palettegen=stats_mode=diff[p];[b][p]paletteuse=dither=bayer:bayer_scale=5:diff_mode=rectangle" \
                -loop 0 "$DIR/$stamp.gif"; then
            result=$DIR/$stamp.gif
        else
            error="the GIF couldn't be made; the video is saved"
        fi
    fi

    printf 'file://%s\n' "$result" | wl-copy --type text/uri-list
    finish done
}

case $1 in
    run) shift; run "$@" ;;
    *) echo "usage: record.sh run STATE TARGET [--region WxH+X+Y] [--gif] [--audio] [--mic]" >&2
       exit 2 ;;
esac
