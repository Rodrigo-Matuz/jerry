#!/bin/sh

JERRY_VERSION=1.9.9

anilist_base="https://graphql.anilist.co"
config_file="$HOME/.config/jerry/jerry.conf"
jerry_editor=${VISUAL:-${EDITOR}}
tmp_dir="/tmp/jerry"
tmp_position="/tmp/jerry_position"

cleanup() {
    # tput clear
    rm -rf "$tmp_dir" 2>/dev/null
    if [ "$image_preview" = true ] && [ "$use_external_menu" = false ]; then
        killall ueberzugpp 2>/dev/null
        rm /tmp/ueberzugpp-* 2>/dev/null
    fi
}
trap cleanup EXIT INT TERM

applications="$HOME/.local/share/applications/jerry"
images_cache_dir="/tmp/jerry/jerry-images"

command -v bat >/dev/null 2>&1 && display="bat" || display="less"
case "$(uname -s)" in
    MINGW* | *Msys) separator=';' && path_thing='' && sed="sed" ;;
    *arwin) sed="gsed" && player="iina" ;;
    *) separator=':' && path_thing="\\" && sed="sed" ;;
esac
command -v notify-send >/dev/null 2>&1 && notify="true" || notify="false"
send_notification() {
    [ "$json_output" = true ] && return
    if [ "$use_external_menu" = false ] || [ -z "$use_external_menu" ]; then
        [ -z "$4" ] && printf "\33[2K\r\033[1;34m%s\n\033[0m" "$1" && return
        [ -n "$4" ] && printf "\33[2K\r\033[1;34m%s - %s\n\033[0m" "$1" "$4" && return
    fi
    [ -z "$2" ] && timeout=3000 || timeout="$2"
    if [ "$notify" = "true" ]; then
        [ -z "$3" ] && notify-send -e "$1" "$4" -t "$timeout" -h string:x-canonical-private-synchronous:jerry
        [ -n "$3" ] && notify-send -e "$1" "$4" -t "$timeout" -i "$3" -h string:x-canonical-private-synchronous:jerry
    fi
}
dep_ch() {
    for dep; do
        command -v "$dep" >/dev/null || send_notification "Program \"$dep\" not found. Please install it."
    done
}
dep_ch "grep" "$sed" "curl" "fzf" || true

if [ "$use_external_menu" = true ]; then
    dep_ch "rofi" || true
fi

usage() {
    printf "
  Usage: %s [options] [query]
  If a query is provided, it will be used to search for an anime, and will default to the 'Watch New Anime' option.

  Options:
    -c, --continue
      Continue watching from currently watching list (using the user's anilist account)
    --dub
      Allows user to watch anime in dub
    -e, --edit
      Edit config file using an editor defined with jerry_editor in the config (\$EDITOR by default). If a config file does not exist, creates one with a default configuration
    -d, --discord
      Display currently watching anime in Discord Rich Presence (jerrydiscordpresence.py is required for this, check the wiki for instructions on how to install it)
    -h, --help
      Show this help message and exit
    -i, --image-preview
      Allows image preview in fzf and rofi
    -j, --json
      Outputs the json containing video links, subtitle links, referrers etc. to stdout
    -l, --language
      Specify the subtitle language
    -n, --number
      Specify the episode number for an anime
    --search-json
      Non-interactively search AniList and print the results as JSON to stdout, then exit.
      Requires jq. Intended for external frontends (e.g. the Vicinae extension); does not
      prompt, download covers, or touch rofi/fzf. Example: jerry --search-json cyberpunk edgerunners
    --continue-json
      Non-interactively fetch the signed-in AniList user's CURRENT/REPEATING anime list
      (the "continue watching" list) and print it as JSON, then exit. Requires jq and
      AniList credentials (prompts for a token on first use, same as the interactive
      continue-watching flow, then caches it). Example: jerry --continue-json
    --list-json [--list-status STATUS]
      Non-interactively fetch the signed-in AniList user's full anime list (optionally
      filtered to one status: CURRENT, REPEATING, COMPLETED, PAUSED, DROPPED, or PLANNING)
      and print it as JSON, then exit. Requires jq and AniList credentials. Includes each
      entry's AniList entry id, list status, progress, and score -- the read side of the
      Update (Episodes, Status, Score) interactive flow. Example:
      jerry --list-json --list-status CURRENT
    --update-entry-json --media-id ID [--set-progress N] [--set-status STATUS] [--set-score N]
      Non-interactively update an AniList list entry's progress, status, and/or score (any
      combination; omitted fields are left unchanged) and print the updated entry as JSON,
      then exit. Requires jq and AniList credentials. The headless equivalent of the
      interactive Update (Episodes, Status, Score) flow. Example:
      jerry --update-entry-json --media-id 21234 --set-progress 5 --set-status CURRENT
    --episodes-json
      Non-interactively resolve a provider's episode list for a given --media-id and print
      it as JSON, then exit. Requires --media-id and jq. Supports miruro (default) and
      allanime (legacy). Example: jerry --episodes-json --media-id 21234 --provider miruro
    --stream-json
      Non-interactively resolve a single episode's stream/subtitle links as JSON, then exit.
      Requires --media-id, --episode-id, and --episode-number (from --episodes-json output).
      Supports miruro (default) and allanime (legacy). Example:
      jerry --stream-json --media-id 21234 --provider miruro --episode-id abc123 --episode-number 5
    --play
      Non-interactively resolve a stream URL and launch mpv directly, driven by --media-id/
      --episode-id/--episode-number instead of prompts. Reuses the normal playback pipeline
      (resume history, Discord presence, etc.) unchanged. Currently allanime only.
    --media-id <id>
      Explicit AniList media ID, used by --episodes-json/--stream-json/--play
    --episode-id <id>
      Explicit provider-native episode/show ID (from --episodes-json), used by --stream-json/--play
    --episode-number <n>
      Explicit episode number, used by --stream-json/--play (also still works with the
      classic interactive -n/--number flag below)
    --translation-type sub|dub
      Explicit sub/dub selection for --stream-json/--play, skipping the interactive prompt
    --rofi, --dmenu, --external-menu
      Use an external menu (instead of the default fzf) to select an anime (default one is rofi, but this can be specified in the config file)
    -q, --quality
      Specify the video quality
    -s, --syncplay
      Watch anime together with friends, using Syncplay (only tested using mpv)
    -u, --update
      Update the script
    -v, --version
      Show the script version
    --vlc
      Use VLC as the video player
    -w, --website
      Choose which website to get video links from (default: allanime) (currently supported: allanime, aniwatch, yugen, hdrezka and crunchyroll)

    Note: 
      All arguments can be specified in the config file as well.
      If an argument is specified in both the config file and the command line, the command line argument will be used.

    Some example usages:
     ${0##*/} -q 720 banana fish
     ${0##*/} --rofi -l russian cyberpunk edgerunners -i -n 2
     ${0##*/} -l spanish cyberpunk edgerunners --number 2 --json

" "${0##*/}"
}

configuration() {
    [ -n "$XDG_CONFIG_HOME" ] && config_dir="$XDG_CONFIG_HOME/jerry" || config_dir="$HOME/.config/jerry"
    [ -n "$XDG_DATA_HOME" ] && data_dir="$XDG_DATA_HOME/jerry" || data_dir="$HOME/.local/share/jerry"
    [ ! -d "$data_dir" ] && mkdir -p "$data_dir"
    #shellcheck disable=1090
    [ -f "$config_file" ] && . "${config_file}"
    if [ -z "$player" ]; then
        case "$(uname -s)" in
            MINGW* | *Msys) player="mpv.exe" ;;
            *) player="mpv" ;;
        esac
    fi
    [ -z "$provider" ] && provider="miruro"
    [ -z "$download_dir" ] && download_dir="$PWD"
    [ -z "$manga_dir" ] && manga_dir="$data_dir/jerry-manga"
    [ -z "$manga_format" ] && manga_format="image"
    [ -z "$manga_opener" ] && manga_opener="feh"
    [ -z "$history_file" ] && history_file="$data_dir/jerry_history.txt"
    [ -z "$subs_language" ] && subs_language="english"
    subs_language="$(printf "%s" "$subs_language" | cut -c2-)"
    [ -z "$use_external_menu" ] && use_external_menu=false
    [ -z "$image_preview" ] && image_preview=false
    [ -z "$json_output" ] && json_output=false
    [ -z "$sub_or_dub" ] && sub_or_dub="sub"
    [ -z "$score_on_completion" ] && score_on_completion="false"
    [ "$no_anilist" = false ] && no_anilist=""
    [ -z "$discord_presence" ] && discord_presence="false"
    [ -z "$presence_script_path" ] && presence_script_path="jerrydiscordpresence.py"
    [ -z "$rofi_prompt_config" ] && rofi_prompt_config="$HOME/.config/rofi/config.rasi"
    if [ -z "$chafa_options" ]; then
        case "$(uname -s)" in
            MINGW* | *Msys) chafa_options="-f symbols" ;;
            *) chafa_options="-f sixel" ;;
        esac
    fi
    [ -z "$show_adult_content" ] && show_adult_content="false"
}

check_credentials() {
    [ -f "$data_dir/anilist_token.txt" ] && access_token=$(cat "$data_dir/anilist_token.txt")
    [ -z "$access_token" ] && printf "Paste your access token from this page:
https://anilist.co/api/v2/oauth/authorize?client_id=9857&response_type=token : " && read -r access_token &&
        echo "$access_token" >"$data_dir/anilist_token.txt"
    [ -f "$data_dir/anilist_user_id.txt" ] && user_id=$(cat "$data_dir/anilist_user_id.txt")
    [ -z "$access_token" ] && exit 1
    [ -z "$user_id" ] &&
        user_id=$(curl -s -X POST "$anilist_base" \
            -H "Content-Type: application/json" \
            -H "Accept: application/json" \
            -H "Authorization: Bearer $access_token" \
            -d "{\"query\":\"query { Viewer { id } }\"}" | $sed -nE "s@.*\"id\":([0-9]*).*@\1@p") &&
        echo "$user_id" >"$data_dir/anilist_user_id.txt"
}

#### SCRAPING FUNCTIONS ####
## MIRURO ##
# AllAnime rotated its AES key/epoch/buildId every few days through 2026 and
# became unmaintainable upstream (ani-cli issue #1993, closed 2026-11-25) --
# ani-cli's own master branch switched its default provider to miruro.cx,
# which needs no crypto at all. Ported verbatim from ani-cli master (as of
# version_number=5.2.1) so this fork gets the same fix. AllAnime code below
# is left in place for anyone who explicitly sets --provider allanime, but
# miruro is now jerry's default.
#shellcheck disable=SC2086
miruro_curl() {
    _curl_status=0
    _response="$(curl -sL -A "$agent" --max-time 10 \
        -w ' %{http_code}' "$@")" || _curl_status=$?

    _http_code=${_response##* }
    _response=${_response% *}

    if [ "$_curl_status" -ne 0 ]; then
        return 1
    fi

    if printf "%s" "$_response" | grep -qi "<title>Just a moment"; then
        return 1
    fi
    case "$_http_code" in
        2??) ;;
        *) return 1 ;;
    esac

    printf "%s" "$_response"
}

# Returns tab-separated "<anilistId>:<miruroShowId>:<malId>\t<title>" lines,
# one per candidate. The AniList id comes straight from miruro's own
# external_ids, so callers can exact-match on AniList media id instead of
# fuzzy-matching titles.
miruro_search() {
    _se_page="$(miruro_curl "$miruro_base/search" --get --data-urlencode "q=$1")" || return 1
    printf "%s" "$_se_page" | grep 'items:\[' | sed 's/.*items:\[//; s/\],entityItems:.*//; s/},{id:"/}\n{id:"/g' |
        sed -nE 's/^\{id:"([^"]+)".*external_ids:\{(.*)\},title:\{(.*)\},format:.*/\1:\n\2\n\3/
            s/^(.*\n.*\n).*english:"([^"]+)".*/\1\2/
            s/^(.*\n.*\n).*romaji:"([^"]*)".*/\1\2/
            s/^(.*)\n(.*mal:\["([^"]+)"\].*\n)/\1\3\n\2/
            s/^(.*)\n.*anilist:\["([^"]+)"\].*\n(.*)$/\2:\1\t\3/p'
}

# Exact AniList-id match over miruro_search() results -- avoids the
# interactive "pick a title, hope it's the right one" flow entirely when the
# caller already has an AniList media id (true for every headless/--*-json
# caller, which all start from AniList search results).
miruro_resolve_by_anilist_id() {
    printf "%s\n" "$2" | grep -m 1 "^$1:"
}

miruro_episodes() {
    _ep_show="${1#*:}"
    _ep_show="${_ep_show%%:*}"
    _ep_page="$(miruro_curl "$miruro_base/watch/$_ep_show/x?ep=1")" || return 1
    printf "%s" "$_ep_page" | grep -oE '[,{;]number:[0-9]+([.][0-9]+)?|[.]number=[0-9]+([.][0-9]+)?' |
        sed 's/^[,{;]number://; s/^[.]number=//' | LC_ALL=C sort -nu
}

miruro_m3u8() {
    [ "${1#*#EXTM3U}" != "$1" ] || return 1
    _m3u8_list="$(printf "%s\n" "$1" | tr -d '\r')"
    _m3u8_base="${2%%\?*}"
    _m3u8_abs="s|>//|>https://|; s|>/|>$(printf "%s" "$2" | cut -d / -f 1-3)/|; \|>https*://|!s|>|>${_m3u8_base%/*}/|"
    _m3u8_audio="$(printf "%s\n" "$_m3u8_list" | grep '^#EXT-X-MEDIA:.*TYPE=AUDIO' | grep -m 1 'DEFAULT=YES')"
    [ -z "$_m3u8_audio" ] && _m3u8_audio="$(printf "%s\n" "$_m3u8_list" | grep -m 1 '^#EXT-X-MEDIA:.*TYPE=AUDIO')"
    _m3u8_audio="$(printf "%s" "$_m3u8_audio" | sed -nE 's/.*URI="([^"]*)".*/>\1/p' | sed "$_m3u8_abs" | cut -c 2-)"
    links="$(printf "%s\n" "$_m3u8_list" | sed -nE '/^#EXT-X-STREAM-INF:/{s/.*RESOLUTION=[0-9]+x([0-9]+).*/\1p/;s/^#.*/default/;N;s/\n([^#[:space:]])/ >\1/p;}' |
        sed "$_m3u8_abs" | sort -n -r -s)"
    [ -n "$links" ] || links="default >$2"
}

# $1 = miruro show id (NOT the compound "anilist:miruro:mal" key -- callers
# pass miruro_show_id, already split out), $2 = sub|dub. Populates $links as
# "<quality> ><url>|<referer>|<origin>|<is_hls 0/1>|<audio_url>|<sub_url>",
# matching the pipe-separated shape select_quality()/play_video() expect.
miruro_media() {
    _me_page=$(miruro_curl "$miruro_base/watch/$1/x?ep=$2") || return 1
    _me_hoisted=$(printf "%s\n" "$_me_page" | grep -m 1 'tracks:\[' | sed 's/tracks:\[.*//')
    _me_tracks=$(printf "%s\n" "$_me_page" | grep 'tracks:\[' | sed 's/.*tracks:\[//; s/\],config:.*//; s/{track:"/\n{track:"/g')
    _me_wanted="ssub sub"
    [ "$3" = "dub" ] && _me_wanted="dub"
    for _me_kind in $_me_wanted; do
        _me_links=$(printf "%s\n" "$_me_tracks" | grep -m 1 -F "{track:\"$_me_kind\"" |
            sed 's/{provider:"/\n{provider:"/g' | grep '^{provider:"' |
            while IFS= read -r _me_prov; do
                _me_sub=$(printf "%s\n" "$_me_prov" | sed 's/} *, *{/}\n{/g' |
                    grep -E 'language:"en(-[^"]+|g)?"|language:"[Ee]nglish"|label:"[Ee]nglish' | sed -n '1h;/[,{]default:true[,}]/h;$!d;x;s/.*file:"\([^"]*\)".*/\1/p')
                if [ -z "$_me_sub" ]; then
                    _me_var=$(printf "%s\n" "$_me_prov" | sed -n 's/.*subtitles:\([a-z]\)[,}].*/\1/p' | head -n 1)
                    [ -n "$_me_var" ] && _me_sub=$(printf "%s\n" "$_me_hoisted" | grep -o "$_me_var"'\[[0-9]*\]={language:"en[^;]*' |
                        sed -n '1h;/[,{]default:true[,}]/h;$!d;x;s/.*file:"\([^"]*\)".*/\1/p')
                fi
                # Scraping a minified JS bundle for the subtitle URL is
                # inherently fuzzy and has been observed to match a
                # thumbnail/sprite image instead (or nothing at all, which
                # leaves $_me_sub as the raw unmatched grep output rather
                # than empty). A bad value here eventually set mpv's
                # --sub-file with no value and crashed playback outright, so
                # require a single-line http(s) URL.
                #
                # Do NOT gate on the URL's file extension: these CDNs
                # routinely serve real ASS/SSA subtitle text behind an
                # opaque extension like ".jpeg" (confirmed by fetching one --
                # content was "[Script Info] ; Script generated by
                # Aegisub..."), and the API's own declared format:"vtt"
                # field is equally unreliable (that same ".jpeg" URL was
                # declared format:"vtt" despite being ASS content). mpv's
                # subtitle demuxer sniffs content, not the URL suffix, so it
                # loads these correctly once handed the URL. The one concrete
                # false-positive seen in practice is krussdomi's "subtitle"
                # track, which is actually an HLS scrub-bar thumbnail
                # playlist (a .m3u8 of .jpg sprites, not a subtitle file at
                # all) -- reject only that shape.
                case "$_me_sub" in
                    *"
"*) _me_sub="" ;;
                esac
                case "$_me_sub" in
                    *.m3u8) _me_sub="" ;;
                    http://* | https://*) ;;
                    *) _me_sub="" ;;
                esac
                printf "%s\n" "$_me_prov" | sed 's/{server:"/\n{server:"/g' | grep '^{server:"' |
                    while IFS= read -r _me_srv; do
                        _me_name=$(printf "%s\n" "$_me_srv" | cut -d '"' -f 2)
                        [ -n "$_me_name" ] || continue
                        _me_refr=$(printf "%s\n" "$_me_srv" | sed -nE 's/.*Referer:"([^"]*)".*/\1/p')
                        _me_origin=$(printf "%s\n" "$_me_srv" | sed -nE 's/.*Origin:"([^"]*)".*/\1/p')
                        [ -n "$_me_origin" ] || _me_origin=$(printf "%s" "$_me_refr" | sed -nE 's|^(https?://[^/]+).*|\1|p')
                        printf "%s\n" "$_me_srv" | grep -o 'streams:\[[^]]*\]' | head -n 1 |
                            sed 's/^streams:\[//; s/\]$//; s/},{url:"/}\n{url:"/g' | grep '^{url:"' |
                            while IFS= read -r _me_stream; do
                                _me_url=$(printf "%s\n" "$_me_stream" | sed -nE 's/.*url:"([^"]+)".*/\1/p')
                                [ -n "$_me_url" ] || continue
                                if printf "%s\n" "$_me_stream" | sed -nE 's/.*format:"([^"]+)".*/\1/p' | grep -q hls; then
                                    _me_playlist=$(miruro_curl ${_me_origin:+-H "Origin: $_me_origin"} \
                                        ${_me_refr:+-H "Referer: $_me_refr"} "$_me_url" 2>/dev/null) || continue
                                    miruro_m3u8 "$_me_playlist" "$_me_url" || continue
                                    _me_hls=1
                                else
                                    _me_q=$(printf "%s\n" "$_me_stream" | sed -nE 's/.*quality:"([^"]+)".*/\1/p')
                                    links="${_me_q:-default} >${_me_url}"
                                    _m3u8_audio=""
                                    _me_hls=0
                                fi
                                printf "%s\n" "$links" | while IFS= read -r _me_line; do
                                    printf '%s %s %s|%s|%s|%s|%s|%s\n' "${_me_line%% *}" "$_me_name" \
                                        "${_me_line#* }" "$_me_refr" "$_me_origin" "$_me_hls" "$_m3u8_audio" "$_me_sub"
                                done
                            done
                    done
            done)
        [ -n "$_me_links" ] && break
    done
    [ -n "$_me_links" ] || return 1
    links=$(printf "%s\n" "$_me_links" | sort -n -r -s)
}

# jerry's own select_quality() (further down) assumes "<quality> >URL" lines
# with nothing else after the URL -- miruro_media() lines carry extra
# pipe-separated referer/origin/hls/audio/subtitle metadata after the URL
# (see the format comment above miruro_media()), so miruro gets its own
# quality picker that also splits that metadata out into globals play_video()
# reads: $miruro_referer, $miruro_origin, $miruro_is_hls, $miruro_audio_link
# (and $subs_links/$subs_arg, reusing the existing mpv subtitle plumbing).
miruro_select_quality() {
    case "$1" in
        best) _mresult=$(printf "%s" "$links" | head -n1) ;;
        worst) _mresult=$(printf "%s" "$links" | grep -E '^[0-9]{3,4}' | tail -n1) ;;
        *) _mresult=$(printf "%s" "$links" | grep -m 1 -F "$1") ;;
    esac
    [ -z "$_mresult" ] && printf "Specified quality not found, defaulting to best\n" 1>&2 && _mresult=$(printf "%s" "$links" | head -n1)
    _mrest="${_mresult#* }"
    _mrest2="${_mrest#* }"
    _murl_meta="${_mrest2#>}"
    video_link="${_murl_meta%%|*}"
    _mmeta="${_murl_meta#*|}"
    miruro_referer=$(printf '%s' "$_mmeta" | cut -d'|' -f1)
    miruro_origin=$(printf '%s' "$_mmeta" | cut -d'|' -f2)
    miruro_is_hls=$(printf '%s' "$_mmeta" | cut -d'|' -f3)
    miruro_audio_link=$(printf '%s' "$_mmeta" | cut -d'|' -f4)
    miruro_sub_link=$(printf '%s' "$_mmeta" | cut -d'|' -f5)
    # Re-validates the same URL miruro_media() already filtered (see its
    # extensive comment on why extension-sniffing is unreliable here) --
    # kept here too since this is the last point before subs_arg is set, and
    # an invalid/empty URL here must NOT leave subs_arg set, or mpv is
    # invoked with `--sub-file` and no value and refuses to start at all
    # (this was the "Playback failed" / exit-on-launch bug).
    case "$miruro_sub_link" in
        *.m3u8 | "") subs_links="" ;;
        http://* | https://*) subs_links="$miruro_sub_link" ;;
        *) subs_links="" ;;
    esac
    if [ -n "$subs_links" ]; then
        subs_arg="--sub-file"
    else
        subs_arg=""
    fi
}

## ALLANIME ##
# this has been adapted from ani-cli

# extract the video links from response of embed urls, extract mp4 links from m3u8 lists
get_links() {
    response="$(curl -e "$allanime_refr" -s "https://${allanime_base}$*" -A "$agent")"
    episode_link="$(printf '%s' "$response" | sed 's|},{|\n|g' | sed -nE 's|.*link":"([^"]*)".*"resolutionStr":"([^"]*)".*|\2 >\1|p;s|.*hls","url":"([^"]*)".*"hardsub_lang":"en-US".*|\1|p')"

    case "$episode_link" in
        *repackager.wixmp.com*)
            extract_link=$(printf "%s" "$episode_link" | cut -d'>' -f2 | sed 's|repackager.wixmp.com/||g;s|\.urlset.*||g')
            for j in $(printf "%s" "$episode_link" | sed -nE 's|.*/,([^/]*),/mp4.*|\1|p' | sed 's|,|\n|g'); do
                printf "%s >%s\n" "$j" "$extract_link" | sed "s|,[^/]*|${j}|g"
            done | sort -nr
            ;;
        *master.m3u8*)
            m3u8_refr=$(printf '%s' "$response" | sed -nE 's|.*Referer":"([^"]*)".*|\1|p') && printf '%s\n' "m3u8_refr >$m3u8_refr" >"$cache_dir/m3u8_refr"
            extract_link=$(printf "%s" "$episode_link" | head -1 | cut -d'>' -f2)
            relative_link=$(printf "%s" "$extract_link" | sed 's|[^/]*$||')
            m3u8_streams="$(curl -e "$m3u8_refr" -s "$extract_link" -A "$agent")"
            printf "%s" "$m3u8_streams" | grep -q "EXTM3U" && printf "%s" "$m3u8_streams" | sed 's|^#EXT-X-STREAM.*x||g; s|,.*|p|g; /^#/d; $!N; s|\n| >|;/EXT-X-I-FRAME/d' |
                sed "s|>|cc>${relative_link}|g" | sort -nr
            printf '%s' "$response" | sed -nE 's|.*"subtitles":\[\{"lang":"en","label":"English","default":"default","src":"([^"]*)".*|subtitle >\1|p' >"$cache_dir/suburl"
            ;;
        *) [ -n "$episode_link" ] && printf "%s\n" "$episode_link" ;;
    esac

    printf "%s" "$*" | grep -q "tools.fast4speed.rsvp" && printf "%s\n" "Yt >$*"
    printf "\033[1;32m%s\033[0m Links Fetched\n" "$provider_name" 1>&2
}

# initialises provider_name and provider_id. First argument is the provider name, 2nd is the regex that matches that provider's link
provider_init() {
    provider_name=$1
    provider_id=$(printf "%s" "$resp" | sed -n "$2" | head -1 | cut -d':' -f2 | sed 's/../&\n/g' | sed 's/^79$/A/g;s/^7a$/B/g;s/^7b$/C/g;s/^7c$/D/g;s/^7d$/E/g;s/^7e$/F/g;s/^7f$/G/g;s/^70$/H/g;s/^71$/I/g;s/^72$/J/g;s/^73$/K/g;s/^74$/L/g;s/^75$/M/g;s/^76$/N/g;s/^77$/O/g;s/^68$/P/g;s/^69$/Q/g;s/^6a$/R/g;s/^6b$/S/g;s/^6c$/T/g;s/^6d$/U/g;s/^6e$/V/g;s/^6f$/W/g;s/^60$/X/g;s/^61$/Y/g;s/^62$/Z/g;s/^59$/a/g;s/^5a$/b/g;s/^5b$/c/g;s/^5c$/d/g;s/^5d$/e/g;s/^5e$/f/g;s/^5f$/g/g;s/^50$/h/g;s/^51$/i/g;s/^52$/j/g;s/^53$/k/g;s/^54$/l/g;s/^55$/m/g;s/^56$/n/g;s/^57$/o/g;s/^48$/p/g;s/^49$/q/g;s/^4a$/r/g;s/^4b$/s/g;s/^4c$/t/g;s/^4d$/u/g;s/^4e$/v/g;s/^4f$/w/g;s/^40$/x/g;s/^41$/y/g;s/^42$/z/g;s/^08$/0/g;s/^09$/1/g;s/^0a$/2/g;s/^0b$/3/g;s/^0c$/4/g;s/^0d$/5/g;s/^0e$/6/g;s/^0f$/7/g;s/^00$/8/g;s/^01$/9/g;s/^15$/-/g;s/^16$/./g;s/^67$/_/g;s/^46$/~/g;s/^02$/:/g;s/^17$/\//g;s/^07$/?/g;s/^1b$/#/g;s/^63$/\[/g;s/^65$/\]/g;s/^78$/@/g;s/^19$/!/g;s/^1c$/$/g;s/^1e$/&/g;s/^10$/\(/g;s/^11$/\)/g;s/^12$/*/g;s/^13$/+/g;s/^14$/,/g;s/^03$/;/g;s/^05$/=/g;s/^1d$/%/g' | tr -d '\n' | sed "s/\/clock/\/clock\.json/")
}

generate_links() {
    case $1 in
        1) provider_init "wixmp" "/Default :/p" ;;    # wixmp(default)(m3u8)(multi) -> (mp4)(multi)
        2) provider_init "youtube" "/Yt-mp4 :/p" ;;   # youtube(mp4)(single)
        3) provider_init "sharepoint" "/S-mp4 :/p" ;; # sharepoint(mp4)(single)
        5) provider_init "filemoon" "/Fm-mp4 :/p" ;;  # filemoon(m3u8)(single)
        *) provider_init "hianime" "/Luf-Mp4 :/p" ;;  # hianime(m3u8)(multi)
    esac
    [ -n "$provider_id" ] && provider_id="${provider_id#/https://${allanime_base}}"
    if [ "$1" = "5" ] && [ -n "$provider_id" ]; then
        get_filemoon_links "$provider_id"
    else
        [ -n "$provider_id" ] && get_links "$provider_id"
    fi
}

select_quality() {
    case "$1" in
        best) result=$(printf "%s" "$links" | head -n1) ;;
        worst) result=$(printf "%s" "$links" | grep -E '^[0-9]{3,4}' | tail -n1) ;;
        *) result=$(printf "%s" "$links" | grep -m 1 "$1") ;;
    esac
    [ -z "$result" ] && printf "Specified quality not found, defaulting to best\n" 1>&2 && result=$(printf "%s" "$links" | head -n1)
    printf "%s" "$result" | cut -d'>' -f2
}

#### GENERAL HELPER FUNCTIONS ####

edit_configuration() {
    if [ -f "$config_file" ]; then
        #shellcheck disable=1090
        . "${config_file}"
        [ -z "$jerry_editor" ] && jerry_editor="vim"
        "$jerry_editor" "$config_file"
    else
        printf "No configuration file found. Would you like to generate a default one? [Y/n] " && read -r generate
        case "$generate" in
            [Nn]*) exit 0 ;;
            *)
                [ ! -d "$config_dir" ] && mkdir -p "$config_dir"
                send_notification "Jerry" "" "" "Getting the latest example config from github..."
                curl -s "https://raw.githubusercontent.com/justchokingaround/jerry/main/examples/jerry.conf" -o "$config_dir/jerry.conf"
                send_notification "Jerry" "" "" "New config generated!"
                #shellcheck disable=1090
                . "${config_file}"
                [ -z "$jerry_editor" ] && jerry_editor="vim"
                "$jerry_editor" "$config_file"
                ;;
        esac
    fi
    exit 0

}

update_script() {
    which_jerry="$(command -v jerry)"
    if [ -z "$which_jerry" ]; then
        send_notification "Can't find jerry in PATH"
        exit 1
    fi

    if [ ! -w "$which_jerry" ]; then
        if [ -n "$(command -v sudo)" ]; then
            exec sudo -s "$which_jerry" "-u"
        else
            send_notification "Insufficient permissions to update and can't find sudo in PATH"
            exit 1
        fi
    fi

    update=$(curl -s "https://raw.githubusercontent.com/justchokingaround/jerry/main/jerry.sh" || exit 1)
    update="$(printf '%s\n' "$update" | diff -u "$which_jerry" - 2>/dev/null)"
    if [ -z "$update" ]; then
        send_notification "Script is up to date :)"
    else
        if printf '%s\n' "$update" | patch "$which_jerry" -; then
            send_notification "Script has been updated!"
        else
            send_notification "Can't update for some reason!"
        fi
    fi
    exit 0
}

check_update() {
    update=$(curl -s "https://raw.githubusercontent.com/justchokingaround/jerry/main/jerry.sh")
    update="$(printf '%s\n' "$update" | diff -u "$(command -v jerry)" - 2>/dev/null)"
    if [ -n "$update" ]; then
        if [ "$use_external_menu" = false ]; then
            printf "%s" "$1" && read -r answer
        else
            answer=$(printf "Yes\nNo" | launcher "$1")
        fi
        case "$answer" in
            [Yy]*) update_script ;;
        esac
    fi
}

get_input() {
    if [ "$use_external_menu" = false ]; then
        printf "%s" "$1" && read -r query
    else
        if [ -n "$rofi_prompt_config" ]; then
            query=$(printf "" | rofi -config "$rofi_prompt_config" -sort -dmenu -i -width 1500 -p "" -mesg "$1")
        else
            query=$(printf "" | launcher "$1")
        fi
    fi
}

generate_desktop() {
    cat <<EOF
[Desktop Entry]
Name=$1
Exec=echo %k %c
Icon=$2
Type=Application
Categories=jerry;
EOF
}

launcher() {
    case "$use_external_menu" in
        true)
            [ -z "$2" ] && rofi -config "$rofi_prompt_config" -sort -matching fuzzy -dmenu -i -width 1500 -p "" -mesg "$1" -matching fuzzy -sorting-method fzf
            [ -n "$2" ] && rofi -config "$rofi_prompt_config" -sort -matching fuzzy -dmenu -i -width 1500 -p "" -mesg "$1" -display-columns "$2" -matching fuzzy -sorting-method fzf
            ;;
        *)
            [ -z "$2" ] && fzf --cycle --reverse --prompt "$1"
            [ -n "$2" ] && fzf --cycle --reverse --prompt "$1" --with-nth "$2" -d "\t"
            ;;
    esac
}

nth() {
    stdin=$(cat -)
    [ -z "$stdin" ] && return 1
    prompt="$1"
    [ $# -ne 1 ] && shift
    line=$(printf "%s" "$stdin" | $sed -nE "s@^([0-9]*)[[:space:]]*[0-9]*[[:space:]]*([0-9/]*)[[:space:]]*[0-9:]*[[:space:]]*(.*)@\1\t\3 - Episode \2@p" | tr '\t' ' ' | launcher "$prompt" | cut -d\  -f1)
    [ -n "$line" ] && printf "%s" "$stdin" | $sed -nE "s@^$line\t(.*)@\1@p" || exit 1
}

download_images() {
    [ ! -d "$manga_dir/$title/chapter_$((progress + 1))" ] && mkdir -p "$manga_dir/$title/chapter_$((progress + 1))"
    send_notification "Downloading images" "" "$images_cache_dir/$media_id.jpg" "$title - Chapter: $((progress + 1)) $chapter_title"
    printf "%s\n" "$1" | while read -r link; do
        number=$(printf "%03d" "$(printf "%s" "$link" | $sed -nE "s@[a-zA-Z]?([0-9]*)-.*@\1@p")")
        image_name=$(printf "%s.%s" "$number" "$(printf "%s" "$link" | $sed -nE "s@.*\.(.*)@\1@p")")
        download_link=$(printf "%s/data/%s/%s" "$mangadex_data_base_url" "$mangadex_hash" "$link")
        curl -s "$download_link" -o "$manga_dir/$title/chapter_$((progress + 1))/$image_name" &
    done
    wait && sleep 2
}

convert_to_pdf() {
    send_notification "Converting $title - Chapter: $((progress + 1)) $chapter_title to PDF" "2000" "$images_cache_dir/$media_id.jpg"
    convert "$manga_dir/$title/chapter_$((progress + 1))"/* "$manga_dir/$title/chapter_$((progress + 1))/$title - Chapter $((progress + 1)).pdf" && wait
}

hdrezka_data_and_translation_id() {
    data_id=$(printf "%s" "$episode_id" | sed -nE "s@[a-z]*/([0-9]*)-.*@\1@p")
    case "$media_type" in
        films)
            default_translator_id=$(curl -s "https://hdrezka.website/${media_type}/$(printf "%s" "$episode_id" | tr '=' '/').html" -A "uwu" --compressed |
                sed -nE "s@.*initCDNMoviesEvents\(${data_id}\, ([0-9]*)\,.*@\1@p")
            ;;
        *)
            default_translator_id=$(curl -s "https://hdrezka.website/${media_type}/$(printf "%s" "$episode_id" | tr '=' '/').html" -A "uwu" --compressed |
                sed -nE "s@.*initCDNSeriesEvents\(${data_id}\, ([0-9]*)\,.*@\1@p")
            ;;
    esac
    translations=$(curl -s "https://hdrezka.website/${media_type}/$(printf "%s" "$episode_id" | tr '=' '/').html" -A "uwu" --compressed |
        sed 's/b-translator__item/\n/g' | sed -nE "s@.*data-translator_id=\"([0-9]*)\"[^>]*>(.*)</li.*@\2\t\1@p" |
        sed 's/<img title="\([^\"]*\)" .*>\(.*\)/(\1)\2/;s/^\(.*\)<\/li><\/ul> <\/div>.*\t\([0-9]*\)/\1\t\2/')
    if [ -z "$translations" ]; then
        translator_id=$default_translator_id
    else
        translator_id=$(printf "%s" "$translations" | fzf --cycle --reverse --with-nth 1 -d "\t" --header "Choose a translation" | cut -f2)
    fi
}

download_thumbnails() {
    printf "%s\n" "$1" | while read -r cover_url media_id title; do
        curl -s -o "$images_cache_dir/$media_id.jpg" "$cover_url" &
        if [ "$use_external_menu" = true ]; then
            entry=/tmp/jerry/applications/"$media_id.desktop"
            generate_desktop "$title" "$images_cache_dir/$media_id.jpg" >"$entry" &
        fi
    done
    sleep $2
}

image_preview_fzf() {
    if [ -n "$use_ueberzugpp" ]; then
        UB_PID_FILE="/tmp/.$(uuidgen)"
        if [ -z "$ueberzug_output" ]; then
            ueberzugpp layer --no-stdin --silent --use-escape-codes --pid-file "$UB_PID_FILE" 2>/dev/null
        else
            ueberzugpp layer -o "$ueberzug_output" --no-stdin --silent --use-escape-codes --pid-file "$UB_PID_FILE" 2>/dev/null
        fi
        UB_PID="$(cat "$UB_PID_FILE")"
        JERRY_UEBERZUG_SOCKET=/tmp/ueberzugpp-"$UB_PID".socket
        choice=$(printf "%s" "$3" | fzf -i -q "$1" --prompt "$2" --cycle --preview-window="$preview_window_size" --preview="ueberzugpp cmd -s $JERRY_UEBERZUG_SOCKET -i fzfpreview -a add -x $ueberzug_x -y $ueberzug_y --max-width $ueberzug_max_width --max-height $ueberzug_max_height -f $images_cache_dir/{2}.jpg" --reverse --with-nth "3" -d "\t")
        ueberzugpp cmd -s "$JERRY_UEBERZUG_SOCKET" -a exit
    else
        case "$(uname -s)" in
            MINGW* | *Msys)
                # Chafa on windows fails to detect terminal preview window size, so it is determined by view_dim
                # TODO: Make $view_dim properly reflect $preview_window_size
                view_dim="$(($(tput cols) / 2 - 4))x$(($(tput lines) - 2))"
                choice=$(printf "%s" "$3" | fzf -i -q "$1" --prompt "$2" --cycle --preview-window="$preview_window_size" --preview="test -f $images_cache_dir/{2}.jpg && chafa --size=$view_dim $chafa_options $images_cache_dir/{2}.jpg || echo 'File not Found'" --reverse --with-nth "3" -d "\t")
                ;;
            *)
                choice=$(printf "%s" "$3" | fzf -i -q "$1" --prompt "$2" --cycle --preview-window="$preview_window_size" --preview="test -f $images_cache_dir/{2}.jpg && chafa $chafa_options $images_cache_dir/{2}.jpg || echo 'File not Found'" --reverse --with-nth "3" -d "\t")
                ;;
        esac
    fi
}

select_desktop_entry() {
    if [ "$use_external_menu" = true ]; then
        [ -n "$image_config_path" ] && choice=$(rofi -config "$rofi_prompt_config" -show drun -drun-categories jerry -filter "$1" -show-icons -theme "$image_config_path" -i -matching fuzzy -sorting-method fzf |
            $sed -nE "s@.*/([0-9]*)\.desktop@\1@p") 2>/dev/null ||
            choice=$(rofi -config "$rofi_prompt_config" -show drun -drun-categories jerry -filter "$1" -show-icons -i -matching fuzzy -sorting-method fzf | $sed -nE "s@.*/([0-9]*)\.desktop@\1@p") 2>/dev/null
    else
        image_preview_fzf "$1" "$2" "$3"
    fi
}

#### ANILIST ANIME FUNCTIONS ####
get_anime_from_list() {
    anime_list=$(curl -s -X POST "$anilist_base" \
        -H 'Content-Type: application/json' \
        -H "Authorization: Bearer $access_token" \
        -d "{\"query\":\"query(\$userId:Int,\$userName:String,\$type:MediaType){MediaListCollection(userId:\$userId,userName:\$userName,type:\$type){lists{name isCustomList isCompletedList:isSplitCompletedList entries{...mediaListEntry}}user{id name avatar{large}mediaListOptions{scoreFormat rowOrder animeList{sectionOrder customLists splitCompletedSectionByFormat theme}mangaList{sectionOrder customLists splitCompletedSectionByFormat theme}}}}}fragment mediaListEntry on MediaList{id mediaId status score progress progressVolumes repeat priority private hiddenFromStatusLists customLists advancedScores notes updatedAt startedAt{year month day}completedAt{year month day}media{id title{userPreferred romaji english native}coverImage{extraLarge large}type format status(version:2)episodes volumes chapters averageScore popularity isAdult countryOfOrigin genres bannerImage nextAiringEpisode{airingAt timeUntilAiring episode} startDate{year month day}}}\",\"variables\":{\"userId\":$user_id,\"type\":\"ANIME\"}}" | $sed "s@},{@\n@g" | $sed -nE "s@.*\"mediaId\":([0-9]*),\"status\":\"($1)\",\"score\":(.*),\"progress\":([0-9]*),.*\"userPreferred\":\"([^\"]*)\".*\"coverImage\":\{\"extraLarge\":\"([^\"]*)\".*\"episode([\"]*)s*[\"]*:([0-9]*).*\"startDate\":\{\"year\":([0-9]*).*@\6\t\1\t\5 \(\9\) \4|\8 episodes \7 \[\3\]@p" | $sed 's/\\\//\//g;s/\"/(releasing)/')
    if [ -z "$anime_list" ]; then
        send_notification "No anime found in your list" "2000"
        exit 1
    fi
    if [ "$use_external_menu" = true ]; then
        case "$image_preview" in
            true)
                download_thumbnails "$anime_list" "1"
                select_desktop_entry "" "Choose anime: " "$anime_list"
                [ -z "$choice" ] && exit 1
                start_year=$(printf "%s" "$choice" | $sed -nE "s@.*\(([0-9?]{4})\).*@\1@p")
                choice=$(printf "%s" "$choice" | $sed -nE "s@\([0-9?]{4}\)@ @p") # remove year from the title
                media_id=$(printf "%s" "$choice" | cut -d\  -f1)
                title=$(printf "%s" "$choice" | $sed -nE "s@$media_id (.*) [0-9?|]* episodes.*@\1@p" | $sed -E 's|\\u.{4}|+|g')
                [ -z "$progress" ] && progress=$(printf "%s" "$choice" | $sed -nE "s@.* ([0-9]*)\|[0-9?]* episodes.*@\1@p")
                episodes_total=$(printf "%s" "$choice" | $sed -nE "s@.*[\| ]([0-9?]*) episodes.*@\1@p")
                [ -z "$episodes_total" ] && episodes_total=9999
                score=$(printf "%s" "$choice" | $sed -nE "s@.* episodes \[([0-9]*)\].*@\1@p")
                ;;
            *)
                tmp_anime_list=$(printf "%s" "$anime_list" | $sed -nE "s@(.*\.[jpneg]*)[[:space:]]*([0-9]*)[[:space:]]*(.*)@\3\t\2\t\1@p")
                choice=$(printf "%s" "$tmp_anime_list" | launcher "Choose anime: " "1")
                [ -z "$choice" ] && exit 1
                start_year=$(printf "%s" "$choice" | $sed -nE "s@.*\(([0-9?]{4})\).*@\1@p")
                choice=$(printf "%s" "$choice" | $sed -nE "s@\([0-9?]{4}\)@ @p") # remove year from the title
                media_id=$(printf "%s" "$choice" | cut -f2)
                title=$(printf "%s" "$choice" | $sed -nE "s@(.*) [0-9?|]* episodes.*@\1@p" | $sed -E 's|\\u.{4}|+|g')
                [ -z "$progress" ] && progress=$(printf "%s" "$choice" | $sed -nE "s@.* ([0-9]*)\|[0-9?]* episodes.*@\1@p")
                episodes_total=$(printf "%s" "$choice" | $sed -nE "s@.*[\| ]([0-9?]*) episodes.*@\1@p")
                [ -z "$episodes_total" ] && episodes_total=9999
                score=$(printf "%s" "$choice" | $sed -nE "s@.* episodes \[([0-9]*)\].*@\1@p")
                ;;
        esac
    else
        case "$image_preview" in
            true)
                download_thumbnails "$anime_list" "2"
                select_desktop_entry "" "Choose anime: " "$anime_list"
                [ -z "$choice" ] && exit 0
                start_year=$(printf "%s" "$choice" | $sed -nE "s@.*\(([0-9?]{4})\).*@\1@p")
                choice=$(printf "%s" "$choice" | $sed -nE "s@\([0-9?]{4}\)@ @p") # remove year from the title
                media_id=$(printf "%s" "$choice" | $sed -nE "s@.* ([0-9]*)\.jpg@\1@p")
                title=$(printf "%s" "$choice" | $sed -nE "s@[[:space:]]*(.*) [0-9?|]* episodes.*@\1@p" | $sed -E 's|\\u.{4}|+|g')
                [ -z "$progress" ] && progress=$(printf "%s" "$choice" | $sed -nE "s@.* ([0-9]*)\|[0-9?]* episodes.*@\1@p")
                episodes_total=$(printf "%s" "$choice" | $sed -nE "s@.*[\| ]([0-9?]*) episodes.*@\1@p")
                [ -z "$episodes_total" ] && episodes_total=9999
                score=$(printf "%s" "$choice" | $sed -nE "s@.* episodes \[([0-9]*)\].*@\1@p")
                ;;
            *)
                choice=$(printf "%s" "$anime_list" | launcher "Choose anime: " "3")
                [ -z "$choice" ] && exit 1
                start_year=$(printf "%s" "$choice" | $sed -nE "s@.*\(([0-9?]{4})\).*@\1@p")
                choice=$(printf "%s" "$choice" | $sed -nE "s@\([0-9?]{4}\)@ @p") # remove year from the title
                media_id=$(printf "%s" "$choice" | cut -f2)
                title=$(printf "%s" "$choice" | $sed -nE "s@.*$media_id\t(.*) [0-9?|]* episodes.*@\1@p" | $sed -E 's|\\u.{4}|+|g')
                [ -z "$progress" ] && progress=$(printf "%s" "$choice" | $sed -nE "s@.* ([0-9]*)\|[0-9?]* episodes.*@\1@p")
                episodes_total=$(printf "%s" "$choice" | $sed -nE "s@.*[\| ]([0-9?]*) episodes.*@\1@p")
                [ -z "$episodes_total" ] && episodes_total=9999
                score=$(printf "%s" "$choice" | $sed -nE "s@.* episodes \[([0-9]*)\].*@\1@p")
                ;;
        esac

        [ -z "$choice" ] && exit 1
        media_id=$(printf "%s" "$choice" | cut -f2)
        title=$(printf "%s" "$choice" | $sed -nE "s@.*$media_id\t(.*) [0-9?|]* episodes.*@\1@p" | $sed -E 's|\\u.{4}|+|g')
        [ -z "$progress" ] && progress=$(printf "%s" "$choice" | $sed -nE "s@.* ([0-9]*)\|[0-9?]* episodes.*@\1@p")
        episodes_total=$(printf "%s" "$choice" | $sed -nE "s@.*[\| ]([0-9?]*) episodes.*@\1@p")
        [ -z "$episodes_total" ] && episodes_total=9999
        score=$(printf "%s" "$choice" | $sed -nE "s@.* episodes \[([0-9]*)\].*@\1@p")
    fi
}

## HEADLESS / JSON FRONTEND SUPPORT ##
# These functions are additive and do not alter the interactive flows above.
# They are the integration surface for external frontends (e.g. the Vicinae
# extension): no rofi/fzf, no prompts, no cover-image side effects, just a
# single AniList GraphQL call whose full response is emitted as real JSON
# (via jq) instead of being torn apart with sed into a tab-separated line.
search_anime_anilist_json() {
    if ! command -v jq >/dev/null 2>&1; then
        printf '{"error":"jq is required for --search-json"}\n' >&2
        return 1
    fi
    if [ "$show_adult_content" = true ]; then
        isAdult_variable=""
    else
        isAdult_variable=",\"isAdult\":false"
    fi
    response=$(curl -s -X POST "$anilist_base" \
        -H 'Content-Type: application/json' \
        -d "{\"query\":\"query(\$page:Int = 1 \$search:String \$isAdult:Boolean = false){Page(page:\$page,perPage:20){media(type:ANIME search:\$search isAdult:\$isAdult sort:[SEARCH_MATCH]){id title{userPreferred}coverImage{extraLarge large color}startDate{year month day}episodes duration genres isAdult averageScore popularity description(asHtml:false)status(version:2)format}}}\",\"variables\":{\"search\":\"$1\"$isAdult_variable}}")

    if ! printf '%s' "$response" | jq -e '.data.Page.media' >/dev/null 2>&1; then
        printf '{"error":"unexpected AniList response","raw":%s}\n' "$(printf '%s' "$response" | jq -Rs .)" >&2
        return 1
    fi

    printf '%s' "$response" | jq '[.data.Page.media[] | {
        mediaId: .id,
        title: .title.userPreferred,
        year: .startDate.year,
        episodes: .episodes,
        duration: .duration,
        status: .status,
        format: .format,
        coverUrl: .coverImage.extraLarge,
        coverColor: .coverImage.color,
        genres: .genres,
        averageScore: .averageScore,
        popularity: .popularity,
        isAdult: .isAdult,
        description: .description
    }]'
}

# Looks up the AniList userPreferred title for a media id. Needed because
# allanime (and most providers) are searched by title text, not AniList id,
# and headless callers only have the id (from --search-json output).
anilist_title_for_media_id() {
    if ! command -v jq >/dev/null 2>&1; then
        printf '{"error":"jq is required"}\n' >&2
        return 1
    fi
    curl -s -X POST "$anilist_base" \
        -H 'Content-Type: application/json' \
        -d "{\"query\":\"query(\$id:Int){Media(id:\$id,type:ANIME){title{userPreferred}}}\",\"variables\":{\"id\":$1}}" |
        jq -r '.data.Media.title.userPreferred // empty'
}

# Non-interactive equivalent of get_episode_info()'s allanime branch: same
# search query, but returns ALL candidate shows as JSON instead of
# auto-selecting the only match or prompting via launcher(). The existing
# interactive get_episode_info() is untouched; this is a parallel function
# so upstream rebases of the scraping logic stay low-conflict.
resolve_allanime_candidates_json() {
    if ! command -v jq >/dev/null 2>&1; then
        printf '{"error":"jq is required for --episodes-json"}\n' >&2
        return 1
    fi
    query_title=$(printf "%s" "$1" | tr ' ' '+')
    response=$(curl -s -X POST "https://api.$allanime_base/api" \
        -H "User-Agent: Mozilla/5.0" \
        -H "Content-Type: application/json" \
        -H "Origin: https://allanime.to" \
        --data-raw '{"variables":{"search":{"allowAdult":false,"allowUnknown":false,"query":"'"$query_title"'"},"limit":40,"page":1,"translationType":"sub","countryOrigin":"ALL"},"query":"query(        $search: SearchInput        $limit:Int        $page: Int        $translationType: VaildTranslationTypeEnumType        $countryOrigin: VaildCountryOriginEnumType    ) {    shows(        search: $search        limit: $limit        page: $page        translationType: $translationType        countryOrigin: $countryOrigin    ) {        edges {            _id name availableEpisodes __typename       }    }}"}')

    if ! printf '%s' "$response" | jq -e '.data.shows.edges' >/dev/null 2>&1; then
        printf '{"error":"unexpected AllAnime response","raw":%s}\n' "$(printf '%s' "$response" | jq -Rs .)" >&2
        return 1
    fi

    printf '%s' "$response" | jq '[.data.shows.edges[] | {
        providerShowId: ._id,
        title: .name,
        episodeCount: .availableEpisodes.sub
    }]'
}

# Non-interactive equivalent of get_episode_info()'s miruro branch: resolves
# AniList-id-exact candidates via miruro's own external_ids (same mechanism
# described above get_episode_info()'s miruro case), falling back to all
# search results if nothing matches exactly. Fetches each candidate's
# episode count via miruro_episodes() (an extra request per candidate --
# cheap when AniList id matching narrows this to one, as it normally does).
resolve_miruro_candidates_json() {
    if ! command -v jq >/dev/null 2>&1; then
        printf '{"error":"jq is required for --episodes-json"}\n' >&2
        return 1
    fi
    miruro_results=$(miruro_search "$2") || {
        printf '{"error":"could not reach miruro.cx"}\n' >&2
        return 1
    }
    if [ -z "$miruro_results" ]; then
        printf '[]'
        return 0
    fi
    exact=$(miruro_resolve_by_anilist_id "$1" "$miruro_results")
    [ -n "$exact" ] && miruro_results="$exact"
    printf '%s\n' "$miruro_results" | while IFS="$(printf '\t')" read -r _mc_key _mc_title; do
        [ -z "$_mc_key" ] && continue
        _mc_show_id="${_mc_key#*:}"
        _mc_show_id="${_mc_show_id%%:*}"
        _mc_count=$(miruro_episodes "$_mc_key" | wc -l | tr -d ' ')
        [ "$_mc_count" -gt 0 ] 2>/dev/null || _mc_count="null"
        jq -cn --arg id "$_mc_show_id" --arg title "$_mc_title" --argjson count "$_mc_count" \
            '{providerShowId:$id, title:$title, episodeCount:$count}'
    done | jq -cs '.'
}

# Shared precondition for --stream-json / --play: both need an episode
# already resolved to a provider-native episode_id + episode_number, which
# the extension obtains from --episodes-json's candidates first.
require_episode_selection() {
    case "$provider" in
        allanime | miruro) ;;
        *)
            printf '{"error":"--stream-json/--play currently only support --provider allanime or miruro (milestone: extend to other providers)"}\n' >&2
            exit 1
            ;;
    esac
    if [ -z "$episode_id" ] || [ -z "$episode_number" ]; then
        printf '{"error":"--episode-id and --episode-number are required"}\n' >&2
        exit 1
    fi
    [ -z "$translation_type" ] && translation_type="$sub_or_dub"
    [ -z "$translation_type" ] && translation_type="sub"
}

episodes_json() {
    if [ -z "$media_id" ]; then
        printf '{"error":"--episodes-json requires --media-id"}\n' >&2
        exit 1
    fi
    anilist_title=$(anilist_title_for_media_id "$media_id")
    if [ -z "$anilist_title" ]; then
        printf '{"error":"could not resolve AniList title for media id %s"}\n' "$media_id" >&2
        exit 1
    fi
    case "$provider" in
        allanime) candidates=$(resolve_allanime_candidates_json "$anilist_title") || exit 1 ;;
        miruro) candidates=$(resolve_miruro_candidates_json "$media_id" "$anilist_title") || exit 1 ;;
        *)
            printf '{"error":"--episodes-json currently only supports --provider allanime or miruro (milestone: extend to other providers)"}\n' >&2
            exit 1
            ;;
    esac
    printf '{"mediaId":%s,"provider":"%s","title":%s,"candidates":%s}\n' \
        "$media_id" "$provider" "$(printf '%s' "$anilist_title" | jq -Rs .)" "$candidates"
}

# Headless equivalent of get_anime_from_list()'s interactive "continue
# watching" flow -- same AniList MediaListCollection query, but returns the
# CURRENT/REPEATING list as JSON instead of an fzf/rofi picker. Reuses
# check_credentials() unchanged (same ~/.local/share/jerry/anilist_token.txt
# / anilist_user_id.txt caches an interactive jerry run would have created,
# or prompts for one here if missing -- this is the one headless entrypoint
# that still needs a real stdin prompt, since AniList's "continue watching"
# list is inherently account-scoped and has no anonymous equivalent).
continue_watching_json() {
    if ! command -v jq >/dev/null 2>&1; then
        printf '{"error":"jq is required for --continue-json"}\n' >&2
        return 1
    fi
    check_credentials
    response=$(curl -s -X POST "$anilist_base" \
        -H 'Content-Type: application/json' \
        -H "Authorization: Bearer $access_token" \
        -d "{\"query\":\"query(\$userId:Int,\$type:MediaType){MediaListCollection(userId:\$userId,type:\$type,status_in:[CURRENT,REPEATING]){lists{entries{mediaId progress media{id title{userPreferred}coverImage{extraLarge color}episodes status(version:2)}}}}}\",\"variables\":{\"userId\":$user_id,\"type\":\"ANIME\"}}")

    if ! printf '%s' "$response" | jq -e '.data.MediaListCollection.lists' >/dev/null 2>&1; then
        printf '{"error":"unexpected AniList response","raw":%s}\n' "$(printf '%s' "$response" | jq -Rs .)" >&2
        return 1
    fi

    printf '%s' "$response" | jq '[.data.MediaListCollection.lists[].entries[] | {
        mediaId: .mediaId,
        title: .media.title.userPreferred,
        progress: .progress,
        episodes: .media.episodes,
        nextEpisode: (.progress + 1),
        coverUrl: .media.coverImage.extraLarge,
        coverColor: .media.coverImage.color,
        status: .media.status
    }]'
}

# Headless equivalent of get_anime_from_list() with an arbitrary status
# filter (CURRENT/REPEATING/COMPLETED/PAUSED/DROPPED/PLANNING), for the
# "Update Anime Info" command: unlike --continue-json this returns the
# user's OWN list status + score per entry (not the media's airing status),
# since that's what an update flow needs to show/edit.
list_json() {
    if ! command -v jq >/dev/null 2>&1; then
        printf '{"error":"jq is required for --list-json"}\n' >&2
        return 1
    fi
    check_credentials
    response=$(curl -s -X POST "$anilist_base" \
        -H 'Content-Type: application/json' \
        -H "Authorization: Bearer $access_token" \
        -d "{\"query\":\"query(\$userId:Int,\$type:MediaType){MediaListCollection(userId:\$userId,type:\$type){lists{entries{id mediaId status score progress media{id title{userPreferred}coverImage{extraLarge color}episodes status(version:2)}}}}}\",\"variables\":{\"userId\":$user_id,\"type\":\"ANIME\"}}")

    if ! printf '%s' "$response" | jq -e '.data.MediaListCollection.lists' >/dev/null 2>&1; then
        printf '{"error":"unexpected AniList response","raw":%s}\n' "$(printf '%s' "$response" | jq -Rs .)" >&2
        return 1
    fi

    printf '%s' "$response" | jq --arg statusFilter "${1:-}" '
        [.data.MediaListCollection.lists[].entries[]
         | select($statusFilter == "" or .status == $statusFilter)
         | {
            entryId: .id,
            mediaId: .mediaId,
            title: .media.title.userPreferred,
            listStatus: .status,
            progress: .progress,
            score: .score,
            episodes: .media.episodes,
            airingStatus: .media.status,
            coverUrl: .media.coverImage.extraLarge,
            coverColor: .media.coverImage.color
        }]'
}

# Headless partial update of an AniList list entry (progress/status/score),
# for the "Update Anime Info" command. Mirrors update_episode_from_list() /
# update_status() / update_score()'s shared SaveMediaListEntry mutation, but
# as a single call that only sets the fields the caller actually passed --
# AniList leaves any field omitted from the GraphQL variables unchanged on
# the existing entry, so this never clobbers progress when only changing
# status (etc), same guarantee the interactive flows rely on.
update_entry_json() {
    if ! command -v jq >/dev/null 2>&1; then
        printf '{"error":"jq is required for --update-entry-json"}\n' >&2
        return 1
    fi
    if [ -z "$media_id" ]; then
        printf '{"error":"--update-entry-json requires --media-id"}\n' >&2
        return 1
    fi
    if [ -z "$set_progress" ] && [ -z "$set_status" ] && [ -z "$set_score" ]; then
        printf '{"error":"--update-entry-json requires at least one of --set-progress, --set-status, --set-score"}\n' >&2
        return 1
    fi
    check_credentials
    _ue_vars="\"mediaId\":$media_id"
    [ -n "$set_progress" ] && _ue_vars="$_ue_vars,\"progress\":$set_progress"
    [ -n "$set_status" ] && _ue_vars="$_ue_vars,\"status\":\"$set_status\""
    [ -n "$set_score" ] && _ue_vars="$_ue_vars,\"score\":$set_score"
    response=$(curl -s -X POST "$anilist_base" \
        -H 'Content-Type: application/json' \
        -H "Authorization: Bearer $access_token" \
        -d "{\"query\":\"mutation(\$mediaId:Int \$status:MediaListStatus \$score:Float \$progress:Int){SaveMediaListEntry(mediaId:\$mediaId status:\$status score:\$score progress:\$progress){id mediaId status score progress media{id title{userPreferred}episodes}}}\",\"variables\":{$_ue_vars}}")

    if printf '%s' "$response" | jq -e '.errors' >/dev/null 2>&1; then
        printf '{"error":"AniList rejected the update","raw":%s}\n' "$(printf '%s' "$response" | jq -Rs .)" >&2
        return 1
    fi
    printf '%s' "$response" | jq '.data.SaveMediaListEntry | {
        entryId: .id,
        mediaId: .mediaId,
        listStatus: .status,
        score: .score,
        progress: .progress,
        title: .media.title.userPreferred,
        episodes: .media.episodes
    }'
}

# Reuses the EXISTING get_json()/extract_from_json() pipeline unchanged.
# extract_from_json() already special-cases json_output=true for allanime
# (and aniwatch/hdrezka) by printing a stream-links JSON object and exiting
# 0 itself -- that's the pre-existing -j/--json behavior. This function just
# supplies episode_id/episode_number/translation_type explicitly instead of
# relying on prior interactive state, so it can be called in a single
# headless invocation.
stream_json() {
    require_episode_selection
    json_output=true
    progress=$((episode_number - 1))
    get_json
    # get_json/extract_from_json exits 0 itself on success for allanime;
    # reaching this line means it didn't produce output.
    printf '{"error":"no stream data returned"}\n' >&2
    exit 1
}

# Headless equivalent of watch_anime(), minus the interactive anime/episode
# selection (caller already resolved media_id/episode_id/episode_number via
# --search-json + --episodes-json) and minus the Sub/Dub prompt (defaults to
# sub_or_dub config, override with --translation-type). Reuses get_json()
# and play_video() completely unchanged, so mpv invocation, resume history,
# and AniList/Discord integrations all keep working exactly as before.
play_headless() {
    require_episode_selection
    using_number=1
    progress=$((episode_number - 1))
    [ -z "$episodes_total" ] && episodes_total=9999
    [ -z "$title" ] && title=$(anilist_title_for_media_id "$media_id")
    # Headless callers haven't run check_credentials(), so there is no
    # AniList access_token available here. Default to local history-only
    # tracking (same behavior as -j/--json and --no-anilist) unless the
    # caller explicitly set no_anilist=0 via config to opt into AniList sync
    # (in which case they're responsible for check_credentials() having run,
    # e.g. by also calling the interactive flow once beforehand).
    [ -z "$no_anilist" ] && no_anilist=1
    get_json
    if [ -z "$video_link" ]; then
        printf '{"error":"could not resolve a stream URL"}\n' >&2
        exit 1
    fi
    play_video
}

search_anime_anilist() {
    if [ "$show_adult_content" = true ]; then
        isAdult_variable=""
    else
        isAdult_variable=",\"isAdult\":false"
    fi
    anime_list=$(curl -s -X POST "$anilist_base" \
        -H 'Content-Type: application/json' \
        -d "{\"query\":\"query(\$page:Int = 1 \$id:Int \$type:MediaType \$isAdult:Boolean = false \$search:String \$format:[MediaFormat]\$status:MediaStatus \$countryOfOrigin:CountryCode \$source:MediaSource \$season:MediaSeason \$seasonYear:Int \$year:String \$onList:Boolean \$yearLesser:FuzzyDateInt \$yearGreater:FuzzyDateInt \$episodeLesser:Int \$episodeGreater:Int \$durationLesser:Int \$durationGreater:Int \$chapterLesser:Int \$chapterGreater:Int \$volumeLesser:Int \$volumeGreater:Int \$licensedBy:[Int]\$isLicensed:Boolean \$genres:[String]\$excludedGenres:[String]\$tags:[String]\$excludedTags:[String]\$minimumTagRank:Int \$sort:[MediaSort]=[POPULARITY_DESC,SCORE_DESC]){Page(page:\$page,perPage:20){pageInfo{total perPage currentPage lastPage hasNextPage}media(id:\$id type:\$type season:\$season format_in:\$format status:\$status countryOfOrigin:\$countryOfOrigin source:\$source search:\$search onList:\$onList seasonYear:\$seasonYear startDate_like:\$year startDate_lesser:\$yearLesser startDate_greater:\$yearGreater episodes_lesser:\$episodeLesser episodes_greater:\$episodeGreater duration_lesser:\$durationLesser duration_greater:\$durationGreater chapters_lesser:\$chapterLesser chapters_greater:\$chapterGreater volumes_lesser:\$volumeLesser volumes_greater:\$volumeGreater licensedById_in:\$licensedBy isLicensed:\$isLicensed genre_in:\$genres genre_not_in:\$excludedGenres tag_in:\$tags tag_not_in:\$excludedTags minimumTagRank:\$minimumTagRank sort:\$sort isAdult:\$isAdult){id title{userPreferred}coverImage{extraLarge large color}startDate{year month day}endDate{year month day}bannerImage season seasonYear description type format status(version:2)episodes duration chapters volumes genres isAdult averageScore popularity nextAiringEpisode{airingAt timeUntilAiring episode}mediaListEntry{id status}studios(isMain:true){edges{isMain node{id name}}}}}}\",\"variables\":{\"page\":1,\"type\":\"ANIME\",\"sort\":\"SEARCH_MATCH\",\"search\":\"$1\"}}" | $sed "s@edges@\n@g" | $sed -nE "s@.*\"id\":([0-9]*),.*\"userPreferred\":\"(.*)\"\},\"coverImage\":.*\"extraLarge\":\"([^\"]*)\".*\"startDate\":\{\"year\":([0-9]*).*\"episode([\"]*)s*[\"]*:([0-9]*).*@\3\t\1\t\2 \(\4\) \6 episodes \5@p" | $sed 's/\\\//\//g;s/\"/(releasing)/')

    if [ "$use_external_menu" = true ]; then
        case "$image_preview" in
            true)
                download_thumbnails "$anime_list" "1"
                select_desktop_entry "" "Choose anime: " "$anime_list"
                [ -z "$choice" ] && exit 1
                start_year=$(printf "%s" "$choice" | $sed -nE "s@.*\(([0-9?]{4})\).*@\1@p")
                choice=$(printf "%s" "$choice" | $sed -nE "s@\([0-9?]{4}\)@ @p") # remove year from the title
                media_id=$(printf "%s" "$choice" | cut -d\  -f1)
                title=$(printf "%s" "$choice" | $sed -nE "s@$media_id (.*) [0-9?]* episodes.*@\1@p")
                episodes_total=$(printf "%s" "$choice" | $sed -nE "s@.*[\| ]([0-9?]*) episodes.*@\1@p")
                [ -z "$episodes_total" ] && episodes_total=9999
                ;;
            *)
                tmp_anime_list=$(printf "%s" "$anime_list" | $sed -nE "s@(.*\.[jpneg]*)[[:space:]]*([0-9]*)[[:space:]]*(.*)@\3\t\2\t\1@p")
                choice=$(printf "%s" "$tmp_anime_list" | launcher "Choose anime: " "1")
                start_year=$(printf "%s" "$choice" | $sed -nE "s@.*\(([0-9?]{4})\).*@\1@p")
                choice=$(printf "%s" "$choice" | $sed -nE "s@\([0-9?]{4}\)@ @p") # remove year from the title
                media_id=$(printf "%s" "$choice" | cut -f2)
                title=$(printf "%s" "$choice" | $sed -nE "s@(.*) [0-9?|]* episodes.*@\1@p")
                [ -z "$progress" ] && progress=$(printf "%s" "$choice" | $sed -nE "s@.* ([0-9]*)\|[0-9?]* episodes.*@\1@p")
                episodes_total=$(printf "%s" "$choice" | $sed -nE "s@.*[\| ]([0-9?]*) episodes.*@\1@p")
                [ -z "$episodes_total" ] && episodes_total=9999
                ;;
        esac
    else
        case "$image_preview" in
            true)
                download_thumbnails "$anime_list" "2"
                select_desktop_entry "" "Choose anime: " "$anime_list"
                [ -z "$choice" ] && exit 0
                start_year=$(printf "%s" "$choice" | $sed -nE "s@.*\(([0-9?]{4})\).*@\1@p")
                choice=$(printf "%s" "$choice" | $sed -nE "s@\([0-9?]{4}\)@ @p") # remove year from the title
                media_id=$(printf "%s" "$choice" | $sed -nE "s@.* ([0-9]*)\.jpg@\1@p")
                title=$(printf "%s" "$choice" | $sed -nE "s@[[:space:]]*(.*) [0-9?|]* episodes.*@\1@p")
                episodes_total=$(printf "%s" "$choice" | $sed -nE "s@.*[\| ]([0-9?]*) episodes.*@\1@p")
                [ -z "$episodes_total" ] && episodes_total=9999
                ;;
            *)
                choice=$(printf "%s" "$anime_list" | launcher "Choose anime: " "3")
                start_year=$(printf "%s" "$choice" | $sed -nE "s@.*\(([0-9?]{4})\).*@\1@p")
                choice=$(printf "%s" "$choice" | $sed -nE "s@\([0-9?]{4}\)@ @p") # remove year from the title
                media_id=$(printf "%s" "$choice" | cut -f2)
                title=$(printf "%s" "$choice" | $sed -nE "s@.*$media_id\t(.*) [0-9?|]* episodes.*@\1@p")
                [ -z "$progress" ] && progress=$(printf "%s" "$choice" | $sed -nE "s@.* ([0-9]*)\|[0-9?]* episodes.*@\1@p")
                episodes_total=$(printf "%s" "$choice" | $sed -nE "s@.*[\| ]([0-9?]*) episodes.*@\1@p")
                ;;
        esac

        [ -z "$choice" ] && exit 0
        media_id=$(printf "%s" "$choice" | cut -f2)
        title=$(printf "%s" "$choice" | $sed -nE "s@.*$media_id\t(.*) [0-9?|]* episodes.*@\1@p")
        [ -z "$progress" ] && progress=$(printf "%s" "$choice" | $sed -nE "s@.* ([0-9]*)\|[0-9?]* episodes.*@\1@p")
        episodes_total=$(printf "%s" "$choice" | $sed -nE "s@.*[\| ]([0-9?]*) episodes.*@\1@p")
    fi
    [ -z "$title" ] && exit 0

    if [ -n "$no_anilist" ]; then
        if [ "$show_adult_content" = true ]; then
            isAdult_variable=""
        else
            isAdult_variable=",\"isAdult\":false"
        fi

        episodes_total=$(curl -s -X POST "https://graphql.anilist.co" -A "uwu" -H "Accept: application/json" -H "Content-Type: application/json" --data-raw "{\"query\":\"query media(\$id:Int,\$type:MediaType,\$isAdult:Boolean){Media(id:\$id,type:\$type,isAdult:\$isAdult){episodes nextAiringEpisode{episode}}}\",\"variables\":{\"id\":\"${media_id}\",\"type\":\"ANIME\"$isAdult_variable}}" | $sed -nE "s@.*episode([s]{0,1})\":([0-9]+).*@\1\2@p")
        numeric_part=$(printf "%s" "$episodes_total" | sed -nE "s@s([0-9]*)@\1@p")
        [ -n "$numeric_part" ] && episodes_total=$numeric_part || episodes_total=$((episodes_total - 1))

        [ -n "$progress" ] && return
        if [ "$episodes_total" = 1 ]; then
            progress=0
        else
            [ -z "$episodes_total" ] && episodes_total=9999
            if [ "$use_external_menu" = true ]; then
                if [ -n "$rofi_prompt_config" ]; then
                    progress=$(printf "" | rofi -config "$rofi_prompt_config" -sort -dmenu -i -width 1500 -p "" -mesg "Please enter the episode number (1-${episodes_total}): ")
                else
                    progress=$(printf "" | launcher "Please enter the episode number (1-${episodes_total}): ")
                fi
            else
                printf "%s" "Please enter the episode number (1-${episodes_total}): " && read -r progress
                [ -z "$progress" ] && progress=$episodes_total
            fi
            if [ -z "$progress" ]; then
                send_notification "Error" "1000" "$images_cache_dir/$media_id.jpg" "No episode number provided"
                exit 1
            fi
            progress=$((progress - 1))
        fi
    fi
}

update_progress() {
    curl -s -X POST "$anilist_base" \
        -H 'Content-Type: application/json' \
        -H "Authorization: Bearer $access_token" \
        -d "{\"query\":\"mutation(\$id:Int \$mediaId:Int \$status:MediaListStatus \$score:Float \$progress:Int \$progressVolumes:Int \$repeat:Int \$private:Boolean \$notes:String \$customLists:[String]\$hiddenFromStatusLists:Boolean \$advancedScores:[Float]\$startedAt:FuzzyDateInput \$completedAt:FuzzyDateInput){SaveMediaListEntry(id:\$id mediaId:\$mediaId status:\$status score:\$score progress:\$progress progressVolumes:\$progressVolumes repeat:\$repeat private:\$private notes:\$notes customLists:\$customLists hiddenFromStatusLists:\$hiddenFromStatusLists advancedScores:\$advancedScores startedAt:\$startedAt completedAt:\$completedAt){id mediaId status score advancedScores progress progressVolumes repeat priority private hiddenFromStatusLists customLists notes updatedAt startedAt{year month day}completedAt{year month day}user{id name}media{id title{userPreferred}coverImage{large}type format status episodes volumes chapters averageScore popularity isAdult startDate{year}}}}\",\"variables\":{\"status\":\"$3\",\"progress\":$1,\"mediaId\":$2}}"
    [ "$3" = "COMPLETED" ] && send_notification "Completed $title" "5000"
    [ "$3" = "COMPLETED" ] && $sed -i "/$media_id/d" "$history_file" 2>/dev/null
}

update_episode_from_list() {
    status_choice=$(printf "CURRENT\nREPEATING\nCOMPLETED\nPAUSED\nDROPPED\nPLANNING" | launcher "Filter by status: ")
    get_anime_from_list "$status_choice"

    if [ -z "$title" ] || [ -z "$progress" ]; then
        exit 0
    fi

    send_notification "Current progress: $progress/$episodes_total episodes watched" "5000"

    if [ "$use_external_menu" = false ]; then
        printf "Enter a new episode number: "
        read -r new_episode_number
    else
        new_episode_number=$(printf "" | launcher "Enter a new episode number: ")
    fi
    [ "$new_episode_number" -gt "$episodes_total" ] && new_episode_number=$episodes_total
    [ "$new_episode_number" -lt 0 ] && new_episode_number=0

    if [ -z "$new_episode_number" ]; then
        send_notification "No episode number given"
        exit 1
    fi

    send_notification "Updating progress for $title..."
    [ "$new_episode_number" -eq "$episodes_total" ] && status="COMPLETED" || status="CURRENT"
    response=$(update_progress "$new_episode_number" "$media_id" "$status")
    send_notification "New progress: $new_episode_number/$episodes_total episodes watched"
    [ "$new_episode_number" -eq "$episodes_total" ] && send_notification "Completed $title"
}

#### ANILIST MANGA FUNCTIONS ####
get_manga_from_list() {
    manga_list=$(curl -s -X POST "$anilist_base" \
        -H 'Content-Type: application/json' \
        -H "Authorization: Bearer $access_token" \
        -d "{\"query\":\"query(\$userId:Int,\$userName:String,\$type:MediaType){MediaListCollection(userId:\$userId,userName:\$userName,type:\$type){lists{name isCustomList isCompletedList:isSplitCompletedList entries{...mediaListEntry}}user{id name avatar{large}mediaListOptions{scoreFormat rowOrder animeList{sectionOrder customLists splitCompletedSectionByFormat theme}mangaList{sectionOrder customLists splitCompletedSectionByFormat theme}}}}}fragment mediaListEntry on MediaList{id mediaId status score progress progressVolumes repeat priority private hiddenFromStatusLists customLists advancedScores notes updatedAt startedAt{year month day}completedAt{year month day}media{id title{userPreferred romaji english native}coverImage{extraLarge large}type format status(version:2)episodes volumes chapters averageScore popularity isAdult countryOfOrigin genres bannerImage startDate{year month day}}}\",\"variables\":{\"userId\":$user_id,\"type\":\"MANGA\"}}" |
        tr "\[|\]" "\n" | $sed -nE "s@.*\"mediaId\":([0-9]*),\"status\":\"($1)\",\"score\":(.*),\"progress\":([0-9]*),.*\"userPreferred\":\"([^\"]*)\".*\"coverImage\":\{\"extraLarge\":\"([^\"]*)\".*\"chapters\":([0-9]*).*@\6\t\1\t\5 \4|\7 chapters \[\3\]@p" | $sed 's/\\\//\//g')

    if [ "$use_external_menu" = true ]; then
        case "$image_preview" in
            true)
                download_thumbnails "$manga_list" "1"
                select_desktop_entry "" "Choose manga: " "$manga_list"
                [ -z "$choice" ] && exit 1
                media_id=$(printf "%s" "$choice" | cut -d\  -f1)
                title=$(printf "%s" "$choice" | $sed -nE "s@$media_id (.*) [0-9?|]* chapters.*@\1@p" | $sed -E 's|\\u.{4}|+|g')
                [ -z "$progress" ] && progress=$(printf "%s" "$choice" | $sed -nE "s@.* ([0-9]*)\|[0-9?]* chapters.*@\1@p")
                chapters_total=$(printf "%s" "$choice" | $sed -nE "s@.*\|([0-9?]*) chapters.*@\1@p")
                score=$(printf "%s" "$choice" | $sed -nE "s@.*\|[0-9?]* chapters[[:space:]]*\[([0-9]*)\][[:space:]]*.*@\1@p")
                ;;
            *)
                tmp_manga_list=$(printf "%s" "$manga_list" | $sed -nE "s@(.*\.[jpneg]*)[[:space:]]*([0-9]*)[[:space:]]*(.*)@\3\t\2\t\1@p")
                choice=$(printf "%s" "$tmp_manga_list" | launcher "Choose manga: " "1")
                [ -z "$choice" ] && exit 1
                media_id=$(printf "%s" "$choice" | cut -f2)
                title=$(printf "%s" "$choice" | $sed -nE "s@(.*) [0-9?|]* chapters.*@\1@p" | $sed -E 's|\\u.{4}|+|g')
                [ -z "$progress" ] && progress=$(printf "%s" "$choice" | $sed -nE "s@.* ([0-9]*)\|[0-9?]* chapters.*@\1@p")
                chapters_total=$(printf "%s" "$choice" | $sed -nE "s@.*\|([0-9?]*) chapters.*@\1@p")
                score=$(printf "%s" "$choice" | $sed -nE "s@.*\|[0-9?]* chapters[[:space:]]*\[([0-9]*)\][[:space:]]*.*@\1@p")
                ;;
        esac
    else
        case "$image_preview" in
            true)
                download_thumbnails "$manga_list" "1"
                select_desktop_entry "" "Choose manga: " "$manga_list"
                ;;
            *)
                choice=$(printf "%s" "$manga_list" | launcher "Choose manga: " "3")
                ;;
        esac
        [ -z "$choice" ] && exit 1
        media_id=$(printf "%s" "$choice" | cut -f2)
        title=$(printf "%s" "$choice" | $sed -nE "s@.*$media_id\t(.*) [0-9?|]* chapters.*@\1@p" | $sed -E 's|\\u.{4}|+|g')
        [ -z "$progress" ] && progress=$(printf "%s" "$choice" | $sed -nE "s@.* ([0-9]*)\|[0-9?]* chapters.*@\1@p")
        chapters_total=$(printf "%s" "$choice" | $sed -nE "s@.*\|([0-9?]*) chapters.*@\1@p")
        score=$(printf "%s" "$choice" | $sed -nE "s@.*\|[0-9?]* chapters[[:space:]]*\[([0-9]*)\][[:space:]]*.*@\1@p")
    fi
}

search_manga_anilist() {
    if [ "$show_adult_content" = true ]; then
        isAdult_variable=""
    else
        isAdult_variable=",\"isAdult\":false"
    fi

    manga_list=$(curl -s -X POST "$anilist_base" \
        -H 'Content-Type: application/json' \
        -d "{\"query\":\"query(\$page:Int = 1 \$id:Int \$type:MediaType \$isAdult:Boolean \$search:String \$format:[MediaFormat]\$status:MediaStatus \$countryOfOrigin:CountryCode \$source:MediaSource \$season:MediaSeason \$seasonYear:Int \$year:String \$onList:Boolean \$yearLesser:FuzzyDateInt \$yearGreater:FuzzyDateInt \$episodeLesser:Int \$episodeGreater:Int \$durationLesser:Int \$durationGreater:Int \$chapterLesser:Int \$chapterGreater:Int \$volumeLesser:Int \$volumeGreater:Int \$licensedBy:[Int]\$isLicensed:Boolean \$genres:[String]\$excludedGenres:[String]\$tags:[String]\$excludedTags:[String]\$minimumTagRank:Int \$sort:[MediaSort]=[POPULARITY_DESC,SCORE_DESC]){Page(page:\$page,perPage:20){pageInfo{total perPage currentPage lastPage hasNextPage}media(id:\$id type:\$type season:\$season format_in:\$format status:\$status countryOfOrigin:\$countryOfOrigin source:\$source search:\$search onList:\$onList seasonYear:\$seasonYear startDate_like:\$year startDate_lesser:\$yearLesser startDate_greater:\$yearGreater episodes_lesser:\$episodeLesser episodes_greater:\$episodeGreater duration_lesser:\$durationLesser duration_greater:\$durationGreater chapters_lesser:\$chapterLesser chapters_greater:\$chapterGreater volumes_lesser:\$volumeLesser volumes_greater:\$volumeGreater licensedById_in:\$licensedBy isLicensed:\$isLicensed genre_in:\$genres genre_not_in:\$excludedGenres tag_in:\$tags tag_not_in:\$excludedTags minimumTagRank:\$minimumTagRank sort:\$sort isAdult:\$isAdult){id title{userPreferred}coverImage{extraLarge large color}startDate{year month day}endDate{year month day}bannerImage season seasonYear description type format status(version:2)episodes duration chapters volumes genres isAdult averageScore popularity nextAiringEpisode{airingAt timeUntilAiring episode}mediaListEntry{id status}studios(isMain:true){edges{isMain node{id name}}}}}}\",\"variables\":{\"page\":1,\"type\":\"MANGA\",\"sort\":\"SEARCH_MATCH\",\"search\":\"$1\"$isAdult_variable}}" |
        tr "\[\]" "\n" | $sed -nE "s@.*\"id\":([0-9]*),.*\"userPreferred\":\"(.*)\"\},\"coverImage\":.*\"extraLarge\":\"([^\"]*)\".*\"chapters\":([^,]*),.*@\3\t\1\t\2 \4 chapters@p" | $sed 's/\\\//\//g;s/null/?/')

    if [ "$use_external_menu" = true ]; then
        case "$image_preview" in
            true)
                download_thumbnails "$manga_list" "1"
                select_desktop_entry "" "Choose manga: " "$manga_list"
                [ -z "$choice" ] && exit 1
                media_id=$(printf "%s" "$choice" | cut -d\  -f1)
                title=$(printf "%s" "$choice" | $sed -nE "s@$media_id (.*) [0-9?]* chapters.*@\1@p")
                chapters_total=$(printf "%s" "$choice" | $sed -nE "s@.* ([0-9?]*) chapters.*@\1@p")
                ;;
            *)
                tmp_manga_list=$(printf "%s" "$manga_list" | $sed -nE "s@(.*\.[jpneg]*)[[:space:]]*([0-9]*)[[:space:]]*(.*)@\3\t\2\t\1@p")
                choice=$(printf "%s" "$tmp_manga_list" | launcher "Choose manga: " "1")
                media_id=$(printf "%s" "$choice" | cut -f2)
                title=$(printf "%s" "$choice" | $sed -nE "s@(.*) [0-9?|]* chapters.*@\1@p")
                [ -z "$progress" ] && progress=$(printf "%s" "$choice" | $sed -nE "s@.* ([0-9]*)\|[0-9?]* chapters.*@\1@p")
                chapters_total=$(printf "%s" "$choice" | $sed -nE "s@.*\|([0-9?]*) chapters.*@\1@p")
                ;;
        esac
    else
        case "$image_preview" in
            true)
                download_thumbnails "$manga_list" "1"
                select_desktop_entry "" "Choose manga: " "$manga_list"
                ;;
            *)
                choice=$(printf "%s" "$manga_list" | launcher "Choose manga: " "3")
                ;;
        esac
        [ -z "$choice" ] && exit 0
        media_id=$(printf "%s" "$choice" | cut -f2)
        title=$(printf "%s" "$choice" | $sed -nE "s@.*$media_id\t(.*) [0-9?|]* chapters.*@\1@p")
        [ -z "$progress" ] && progress=$(printf "%s" "$choice" | $sed -nE "s@.* ([0-9]*)\|[0-9?]* chapters.*@\1@p")
        chapters_total=$(printf "%s" "$choice" | $sed -nE "s@.*\|([0-9?]*) chapters.*@\1@p")
    fi

    [ -z "$title" ] && exit 0
}

update_chapter_from_list() {
    status_choice=$(printf "CURRENT\nREPEATING\nCOMPLETED\nPAUSED\nDROPPED\nPLANNING" | launcher "Filter by status: ")
    get_manga_from_list "$status_choice"

    if [ -z "$title" ] || [ -z "$progress" ]; then
        exit 0
    fi

    send_notification "Current progress: $progress/$chapters_total chapters read" "5000"

    if [ "$use_external_menu" = false ]; then
        printf "Enter a new chapters read number: "
        read -r new_chapter_number
    else
        new_chapter_number=$(printf "" | launcher "Enter a new chapters read number: ")
    fi
    [ "$new_chapter_number" -gt "$chapters_total" ] && new_chapter_number=$chapters_total
    [ "$new_chapter_number" -lt 0 ] && new_chapter_number=0

    if [ -z "$chapters_total" ]; then
        send_notification "No chapter number given"
        exit 1
    fi

    send_notification "Updating progress for $title..."
    [ "$new_chapter_number" -eq "$chapters_total" ] && status="COMPLETED" || status="CURRENT"
    response=$(update_progress "$new_chapter_number" "$media_id" "$status")
    send_notification "New progress: $new_chapter_number/$chapters_total chapters read"
    [ "$new_chapter_number" -eq "$chapters_total" ] && send_notification "Completed $title"
}

#### ANILIST META FUICTIONS ####

update_status() {
    status_choice=$(printf "CURRENT\nREPEATING\nCOMPLETED\nPAUSED\nDROPPED\nPLANNING" | launcher "Filter by status: ")
    if [ "$1" = "ANIME" ]; then
        get_anime_from_list "$status_choice"
    else
        get_manga_from_list "$status_choice"
    fi
    [ -z "$title" ] && exit 0
    send_notification "Choose a new status for $title" "5000"
    new_status=$(printf "CURRENT\nREPEATING\nCOMPLETED\nPAUSED\nDROPPED\nPLANNING" | launcher "Choose a new status: ")
    [ -z "$new_status" ] && exit 0
    send_notification "Updating status for $title..."
    response=$(update_progress "$progress" "$media_id" "$new_status")
    if printf "%s" "$response" | grep -q "errors"; then
        send_notification "Failed to update status for $title"
    else
        send_notification "New status: $new_status"
    fi
}

update_score() {
    if [ "$2" = "immediate" ]; then
        [ -z "$percentage_progress" ] || [ "$percentage_progress" -lt 85 ] && return
        [ "$1" = "ANIME" ] && total="$episodes_total"
        [ "$1" = "MANGA" ] && total="$chapters_total"
        [ $((progress + 1)) != "$total" ] && return
    else
        status_choice=$(printf "CURRENT\nREPEATING\nCOMPLETED\nPAUSED\nDROPPED\nPLANNING" | launcher "Filter by status: ")
        case "$1" in
            "ANIME") get_anime_from_list "$status_choice" ;;
            "MANGA") get_manga_from_list "$status_choice" ;;
        esac
    fi
    send_notification "Enter new score for: \"$title\"" "5000"
    send_notification "Current score: $score" "5000"
    if [ "$use_external_menu" = false ]; then
        printf "Enter new score: "
        read -r new_score
    else
        new_score=$(printf "" | launcher "Enter new score: ")
    fi
    [ -z "$new_score" ] && send_notification "No score given" && exit 1
    send_notification "Updating score for $title..."
    response=$(curl -s -X POST "$anilist_base" \
        -H 'Content-Type: application/json' \
        -H "Authorization: Bearer $access_token" \
        -d "{\"query\":\"mutation(\$id:Int \$mediaId:Int \$status:MediaListStatus \$score:Float \$progress:Int \$progressVolumes:Int \$repeat:Int \$private:Boolean \$notes:String \$customLists:[String]\$hiddenFromStatusLists:Boolean \$advancedScores:[Float]\$startedAt:FuzzyDateInput \$completedAt:FuzzyDateInput){SaveMediaListEntry(id:\$id mediaId:\$mediaId status:\$status score:\$score progress:\$progress progressVolumes:\$progressVolumes repeat:\$repeat private:\$private notes:\$notes customLists:\$customLists hiddenFromStatusLists:\$hiddenFromStatusLists advancedScores:\$advancedScores startedAt:\$startedAt completedAt:\$completedAt){id mediaId status score advancedScores progress progressVolumes repeat priority private hiddenFromStatusLists customLists notes updatedAt startedAt{year month day}completedAt{year month day}user{id name}media{id title{userPreferred}coverImage{large}type format status episodes volumes chapters averageScore popularity isAdult startDate{year}}}}\",\"variables\":{\"score\":$new_score,\"mediaId\":$media_id}}")
    if printf "%s" "$response" | grep -q "errors"; then
        send_notification "Failed to update score for $title"
    else
        send_notification "New score: $new_score"
    fi
}

get_anilist_info() {
    case "$1" in
        "ANIME")
            get_input "Search anime: "
            [ -z "$query" ] && exit 1
            search_anime_anilist "$query"
            ;;
        "MANGA")
            get_input "Search manga: "
            [ -z "$query" ] && exit 1
            search_manga_anilist "$query"
            ;;
    esac
    [ -z "$media_id" ] && exit 1
    info="$(curl -s -X POST "$anilist_base" \
        -H 'Content-Type: application/json' \
        -d "{\"query\":\"query media(\$id:Int,\$type:MediaType,\$isAdult:Boolean){Media(id:\$id,type:\$type,isAdult:\$isAdult){id title{userPreferred romaji english native}coverImage{extraLarge large}bannerImage startDate{year month day}endDate{year month day}description season seasonYear type format status(version:2)episodes duration chapters volumes genres synonyms source(version:3)isAdult isLocked meanScore averageScore popularity favourites isFavouriteBlocked hashtag countryOfOrigin isLicensed isFavourite isRecommendationBlocked isFavouriteBlocked isReviewBlocked nextAiringEpisode{airingAt timeUntilAiring episode}relations{edges{id relationType(version:2)node{id title{userPreferred}format type status(version:2)bannerImage coverImage{large}}}}characterPreview:characters(perPage:6,sort:[ROLE,RELEVANCE,ID]){edges{id role name voiceActors(language:JAPANESE,sort:[RELEVANCE,ID]){id name{userPreferred}language:languageV2 image{large}}node{id name{userPreferred}image{large}}}}staffPreview:staff(perPage:8,sort:[RELEVANCE,ID]){edges{id role node{id name{userPreferred}language:languageV2 image{large}}}}studios{edges{isMain node{id name}}}reviewPreview:reviews(perPage:2,sort:[RATING_DESC,ID]){pageInfo{total}nodes{id summary rating ratingAmount user{id name avatar{large}}}}recommendations(perPage:7,sort:[RATING_DESC,ID]){pageInfo{total}nodes{id rating userRating mediaRecommendation{id title{userPreferred}format type status(version:2)bannerImage coverImage{large}}user{id name avatar{large}}}}externalLinks{id site url type language color icon notes isDisabled}streamingEpisodes{site title thumbnail url}trailer{id site}rankings{id rank type format year season allTime context}tags{id name description rank isMediaSpoiler isGeneralSpoiler userId}mediaListEntry{id status score}stats{statusDistribution{status amount}scoreDistribution{score amount}}}}\",\"variables\":{\"id\":$media_id,\"type\":\"$1\"}}" |
        jq -r '.data.Media.description' | $sed "s/<br>/\n/g")"
    if [ "$use_external_menu" = true ]; then
        if ! command -v "zenity" >/dev/null; then
            send_notification "For this feature to work in the rofi mode, you must have zenity installed."
            exit 1
        fi
        zenity --info --text="$info"
    else
        echo "$info" | $display
    fi
}

#### ANIME SCRAPING FUNCTIONS ####
get_episode_info() {
    case "$provider" in
        miruro)
            miruro_results=$(miruro_search "$(printf "%s" "$title" | tr '+' ' ')") || exit 1
            [ -z "$miruro_results" ] && exit 1
            # Exact AniList-id match first (always available: jerry already
            # resolved $media_id via AniList before calling watch_anime()) --
            # this is what removes the "pick blind, go back, recount" problem
            # the fuzzy allanime title search had: there's only ever one
            # candidate once the AniList id matches, no guessing required.
            miruro_match=$(miruro_resolve_by_anilist_id "$media_id" "$miruro_results")
            if [ -z "$miruro_match" ]; then
                if [ "$(printf "%s\n" "$miruro_results" | wc -l)" -eq 1 ]; then
                    send_notification "Jerry" "" "" "Since there is only one result, it was automatically selected"
                    miruro_match=$miruro_results
                else
                    miruro_match=$(printf "%s" "$miruro_results" | launcher "Choose anime: " 2)
                fi
            fi
            [ -z "$miruro_match" ] && exit 1
            miruro_show_id=$(printf "%s" "$miruro_match" | cut -f1)
            miruro_show_id="${miruro_show_id#*:}"
            miruro_show_id="${miruro_show_id%%:*}"
            episode_number=$((progress + 1))
            episode_info=$(printf "%s\t%s" "$miruro_show_id" "$title")
            ;;
        allanime)
            query_title=$(printf "%s" "$title" | tr ' ' '+')
            response=$(curl -s -X POST "https://api.$allanime_base/api" \
                -H "User-Agent: Mozilla/5.0" \
                -H "Content-Type: application/json" \
                -H "Origin: https://allanime.to" \
                --data-raw '{"variables":{"search":{"allowAdult":false,"allowUnknown":false,"query":"'"$query_title"'"},"limit":40,"page":1,"translationType":"sub","countryOrigin":"ALL"},"query":"query(        $search: SearchInput        $limit:Int        $page: Int        $translationType: VaildTranslationTypeEnumType        $countryOrigin: VaildCountryOriginEnumType    ) {    shows(        search: $search        limit: $limit        page: $page        translationType: $translationType        countryOrigin: $countryOrigin    ) {        edges {            _id name availableEpisodes __typename       }    }}"}' | sed 's|Show|\n|g' | sed -nE 's|.*_id":"([^"]*)","name":"([^"]*)".*sub":([1-9][^,]*).*|\1\t\2 (\3 episodes)|p')
            [ -z "$response" ] && exit 1
            # if it is only one line long, then auto select it
            if [ "$(printf "%s\n" "$response" | wc -l)" -eq 1 ]; then
                send_notification "Jerry" "" "" "Since there is only one result, it was automatically selected"
                choice=$response
            else
                choice=$(printf "%s" "$response" | launcher "Choose anime: " 2)
            fi
            [ -z "$choice" ] && exit 1
            title=$(printf "%s" "$choice" | cut -f2 | sed -E 's| \([0-9]* episodes\)||')
            allanime_id=$(printf "%s" "$choice" | cut -f1)
            episode_number=$((progress + 1))
            episode_info=$(printf "%s\t%s" "$allanime_id" "$title")
            ;;
        aniwatch)
            aniwatch_id=$(curl -s "https://raw.githubusercontent.com/bal-mackup/mal-backup/master/anilist/anime/${media_id}.json" |
                tr -d '\n ' | tr '}' '\n' | $sed -nE "s@.*\"Zoro\".*\"url\":\".*-([0-9]*)\".*@\1@p")
            episode_info=$(curl -s "https://hianime.to/ajax/v2/episode/list/${aniwatch_id}" | $sed -e "s/</\n/g" -e "s/\\\\//g" | $sed -nE "s_.*a title=\"([^\"]*)\".*data-id=\"([0-9]*)\".*_\2\t\1_p" | $sed -n "$((progress + 1))p")
            ;;
        yugen)
            href=$(curl -s "https://raw.githubusercontent.com/bal-mackup/mal-backup/master/anilist/anime/${media_id}.json" |
                tr -d '\n' | tr '}' '\n' | $sed -nE 's@.*"YugenAnime".*"url": *"([^"]*)".*@\1@p' | $sed -e "s@tv/anime@tv/watch@")
            href="$href$((progress + 1))/"
            ep_title=$(curl -s "$href" | $sed -nE "s@.*$((progress + 1))\s:\s([^<]*).*@\1@p")
            if [ "$translation_type" = "dub" ]; then
                href=$(printf "%s" "$href" | $sed -E 's|(/[^/]+)/([0-9]+)/$|\1-dub/\2/|')
            fi
            yugen_id=$(curl -s "$href" | $sed -nE "s@.*id=\"main-embed\" src=\".*/e/([^/]*)/\".*@\1@p")
            episode_info=$(printf "%s\t%s" "$yugen_id" "$ep_title" | head -1)
            ;;
        hdrezka)
            query=$(curl -s "https://raw.githubusercontent.com/bal-mackup/mal-backup/master/anilist/anime/${media_id}.json" |
                sed -nE "s@.*\"title\":.\"([^\"]*)\".*@\1@p" | head -1 | tr ' ' '+')
            request=$(curl -s "https://hdrezka.website/search/?do=search&subaction=search&q=${query}" -A "uwu" --compressed)
            response=$(printf "%s" "$request" | sed "s/<img/\n/g" | sed -nE "s@.*src=\"([^\"]*)\".*<a href=\"https://hdrezka\.website/(.*)/(.*)/(.*)\.html\">([^<]*)</a> <div>([0-9]*).*@\3/\4\t\5 [\6]\t\2@p")
            if [ -z "$response" ]; then
                send_notification "Error" "Could not query the anime on hdrezka"
                exit 1
            fi
            if [ "$(printf "%s\n" "$response" | wc -l)" -eq 1 ]; then
                send_notification "Jerry" "" "" "Since there is only one result, it was automatically selected"
                episode_info=$response
            else
                episode_info=$(printf "%s" "$response" | launcher "Choose anime: " 2)
            fi
            ;;
        aniworld)
            query=$(curl -s "https://raw.githubusercontent.com/bal-mackup/mal-backup/master/anilist/anime/${media_id}.json" |
                sed -nE "s@.*\"title\":.\"([^\"]*)\".*@\1@p" | head -1 | tr ' ' '+')
            request=$(curl -s "https://aniworld.to/ajax/search" -X POST --data-raw "keyword=${query}")
            response=$(printf "%s" "$request" | tr '{}' '\n' | sed -nE "s@.*title\":\"([^\"]*)\".*\"link\":\"([^\"]*)\".*@\1\t\2@p" | sed 's/<\\\/em>//g; s/<em>//g')
            if [ -z "$response" ]; then
                send_notification "Error" "Could not query the anime on aniworld"
                exit 1
            fi
            if [ "$(printf "%s\n" "$response" | wc -l)" -eq 1 ]; then
                send_notification "Jerry" "" "" "Since there is only one result, it was automatically selected"
                episode_info=$response
            else
                episode_info=$(printf "%s" "$response" | launcher "Choose anime: " 1)
            fi
            ;;
        crunchyroll)
            cr_href=$(curl -s "https://raw.githubusercontent.com/bal-mackup/mal-backup/master/anilist/anime/${media_id}.json" |
                tr -d '\n ' | tr '}' '\n' | $sed -nE "s@.*\"Crunchyroll\".*\"url\":\"([^\"]*)\".*@\1@p" | head -1)
            cr_id=$(printf "%s" "$cr_href" | sed -nE "s@.*/([^\/]*)/.*@\1@p")
            access_token=$(curl -s -X POST -H "Authorization: Basic Y3Jfd2ViOg==" -d "grant_type=client_id&scope=offline_access" "https://www.crunchyroll.com/auth/v1/token" | sed -nE "s@.*\"access_token\":\"([^\"]*)\".*@\1@p")
            season_id=$(curl -s "https://www.crunchyroll.com/content/v2/cms/series/${cr_id}/seasons" \
                -H "authorization: Bearer ${access_token}" | sed -nE "s@.*\"id\":\"([^\"]*)\".*@\1@p")
            response=$(curl -s "https://www.crunchyroll.com/content/v2/cms/seasons/${season_id}/episodes" \
                -H "authorization: Bearer ${access_token}" | sed "s/},{/\n/g")
            title=$(printf "%s" "$response" | sed -nE "s@.*\"title\":\"([^\"]*)\".*@\1@p" | sed -n "$((progress + 1))p")
            eid=$(printf "%s\n" "$response" | sed -nE "s@.*\"id\":\"([^\"]*)\".*@\1@p" | sed -n $((progress + 1))p)
            episode_info="$(printf "%s\t%s" "$eid" "$title")"
            ;;
    esac
}

extract_from_json() {
    case "$provider" in
        allanime)
            resp=$(printf "%s" "$json_data" | tr '{}' '\n' | sed 's|\\u002F|\/|g;s|\\||g' | sed -nE 's|.*sourceUrl":"--([^"]*)".*sourceName":"([^"]*)".*|\2 :\1|p')
            # generate links into sequential files
            cache_dir="$(mktemp -d)"
            link_providers="1 2 3 4 5"
            for link_provider in $link_providers; do
                generate_links "$link_provider" >"$cache_dir"/"$link_provider" &
            done
            wait
            # select the link with matching quality
            links=$(cat "$cache_dir"/* | sed 's|^Mp4-||g;/http/!d' | sort -g -r -s)
            if [ "$json_output" = true ]; then
                printf '{\n'
                for file in $cache_dir/*; do
                    if [ -s "$file" ]; then
                        provider=$(basename "$file")
                        printf '  "%s": {\n' "provider_$provider"
                        cat $file | while read -r quality url; do
                            printf '    "%s": "%s",\n' "$quality" "${url#>}"
                        done
                        [ "$provider" = "5" ] && printf '  }\n' || printf '  },\n'
                    fi
                done
                printf '}\n'
                exit 0
            fi
            video_link=$(select_quality "$quality")
            rm -r "$cache_dir"
            ;;
        aniwatch)

            video_link=$(printf "%s" "$json_data" | tr '[' '\n' | $sed -nE 's@.*\"file\":\"(.*\.m3u8).*@\1@p' | head -1)
            [ -n "$quality" ] && video_link=$(printf "%s" "$video_link" | $sed -e "s|/playlist.m3u8|/$quality/index.m3u8|")

            subs_links=$(printf "%s" "$json_data" | tr "{}" "\n" | $sed -nE "s@.*\"file\":\"([^\"]*)\",\"label\":\"(.$subs_language)[,\"\ ].*@\1@p")
            subs_arg="--sub-file"
            num_subs=$(printf "%s" "$subs_links" | wc -l)
            if [ "$num_subs" -gt 0 ]; then
                subs_links=$(printf "%s" "$subs_links" | $sed -e "s/:/\\$path_thing:/g" -e "H;1h;\$!d;x;y/\n/$separator/" -e "s/$separator\$//")
                subs_arg="--sub-files"
            fi
            [ -z "$subs_links" ] && send_notification "No subtitles found"

            if [ "$json_output" = true ]; then
                printf "%s\n" "$json_data"
                exit 0
            fi
            subs_links=$(printf "%s" "$json_data" | tr "{}" "\n" | $sed -nE "s@\"file\":\"([^\"]*)\",\"label\":\"(.$subs_language)[,\"\ ].*@\1@p")
            num_subs=$(printf "%s" "$subs_links" | wc -l)
            if [ "$num_subs" -gt 0 ]; then
                subs_links=$(printf "%s" "$subs_links" | $sed -e "s/:/\\$path_thing:/g" -e "H;1h;\$!d;x;y/\n/$separator/" -e "s/$separator\$//")
                subs_arg="--sub-files=$subs_links"
            else
                subs_arg="--sub-file=$subs_links"
            fi
            [ -z "$subs_links" ] && send_notification "No subtitles found"
            ;;
        yugen)
            if [ "$json_output" = true ]; then
                printf "%s\n" "$json_data"
                exit 0
            fi
            hls_link_1=$(printf "%s" "$json_data" | tr '{}' '\n' | $sed -nE "s@.*\"hls\": \[\"([^\"]*)\".*@\1@p")
            # hls_link_2=$(printf "%s" "$json_data" | tr '{}' '\n' | $sed -nE "s@.*hls.*, \"([^\"]*)\".\]*@\1@p")
            # gogo_link=$(printf "%s" "$json_data" | tr '{}' '\n' | $sed -nE "s@.*\"src\": \"([^\"]*)\", \"type\": \"embed.*@\1@p")
            if [ -n "$quality" ]; then
                video_link=$(printf "%s" "$hls_link_1" | $sed -e "s/\.m3u8$/\.$quality.m3u8/")
            else
                video_link=$hls_link_1
            fi
            ;;
        hdrezka)
            encrypted_video_link=$(printf "%s" "$json_data" | sed -nE "s@.*\"url\":\"([^\"]*)\".*@\1@p" | sed "s/\\\//g" | sed 's|//_//||g')
            subs_links=$(printf "%s" "$json_data" | sed -nE "s@.*\"subtitle\":\"([^\"]*)\".*@\1@p" |
                sed -e 's/\[[^]]*\]//g' -e 's/,/\n/g' -e 's/\\//g' -e "s/:/\\$path_thing:/g" -e "H;1h;\$!d;x;y/\n/$separator/" -e "s/$separator\$//")
            subs_arg="--sub-files=$subs_links"

            video_links=$(printf "%s" "$encrypted_video_link" | tr ',' '\n' | sed -nE 's@\[([^\]*)\](.*)@"\1":"\2",@p')
            video_links_json=$(printf "%s" "$video_links" | tr -d '\n' | sed "s/,$//g")
            json_data=$(printf "%s" "$json_data" | sed -E "s@\"url\":\"[^\"]*\"@\"url\":\{$video_links_json\}@")
            if [ "$json_output" = true ]; then
                printf "%s\n" "$json_data"
                exit 0
            fi
            if [ -n "$quality" ]; then
                video_link=$(printf "%s" "$video_links" | sed -nE "s@\"${quality}.*\":\".* or ([^\"]*)\".*@\1@p" | tail -1)
            else
                # auto selects best quality
                video_link=$(printf "%s" "$video_links" | sed -nE "s@\".*\":\".* or ([^\"]*)\".*@\1@p" | tail -1)
            fi
            [ -z "$video_link" ] && exit 1
            ;;
    esac
    [ "$((progress + 1))" -eq "$episodes_total" ] && status="COMPLETED" || status="CURRENT"
}

decode_tobeparsed() {
    tmp="$(mktemp)"
    printf '%s' "$1" | base64 -d >"$tmp"
    file_size="$(wc -c <"$tmp")"
    iv="$(dd if="$tmp" bs=1 skip=1 count=12 2>/dev/null | od -A n -t x1 | tr -d ' \n')"
    ctr="${iv}00000002"
    ct_len=$((file_size - 13 - 16))
    plain="$(dd if="$tmp" bs=1 skip=13 count="$ct_len" 2>/dev/null | openssl enc -d -aes-256-ctr -K "$allanime_key" -iv "$ctr" -nosalt -nopad 2>/dev/null)"
    rm -f "$tmp"
    printf '%s' "$plain"
}

b64url_to_hex() {
    _len=$(printf '%s' "$1" | wc -c | tr -d ' ')
    _mod=$(($_len % 4))
    case $_mod in
        2) _pad="==" ;;
        3) _pad="=" ;;
        *) _pad="" ;;
    esac
    printf '%s%s' "$1" "$_pad" | tr -- '-_' '+/' | base64 -d | od -A n -t x1 | tr -d ' \n'
}

get_filemoon_links() {
    response="$(curl -e "$allanime_refr" -s "https://${allanime_base}$1" -A "$agent")"
    _fm_json="$(printf '%s' "$response" | tr -d '\n ' | tr ',' '\n')"
    iv="$(printf '%s' "$_fm_json" | sed -nE 's|^"iv":"([^"]*)"$|\1|p')"
    payload="$(printf '%s' "$_fm_json" | sed -nE 's|^"payload":"([^"]*)"$|\1|p')"
    kp1="$(printf '%s' "$_fm_json" | sed -nE 's|^"key_parts":\["([^"]*)"$|\1|p')"
    kp2="$(printf '%s' "$_fm_json" | sed -nE 's|^"([A-Za-z0-9_-]+)"\]$|\1|p' | head -1)"
    key_hex="$(b64url_to_hex "$kp1")$(b64url_to_hex "$kp2")"
    iv_hex="$(b64url_to_hex "$iv")00000002"
    tmp="$(mktemp)"
    _fm_len=$(printf '%s' "$payload" | wc -c | tr -d ' ')
    _fm_mod=$(($_fm_len % 4))
    case $_fm_mod in
        2) _fm_pad="==" ;;
        3) _fm_pad="=" ;;
        *) _fm_pad="" ;;
    esac
    printf '%s%s' "$payload" "$_fm_pad" | tr -- '-_' '+/' | base64 -d >"$tmp"
    ct_len=$(($(wc -c <"$tmp") - 16))
    plain="$(dd if="$tmp" bs=1 count="$ct_len" 2>/dev/null | openssl enc -d -aes-256-ctr -K "$key_hex" -iv "$iv_hex" -nosalt -nopad 2>/dev/null)"
    rm -f "$tmp"
    printf '%s' "$plain" | tr '{}\[\]' '\n' |
        sed -nE 's|.*"url":"([^"]*)".*"height":([0-9]+).*|\2 >\1|p;s|.*"height":([0-9]+).*"url":"([^"]*)".*|\1 >\2|p' |
        sed 's|\\u0026|\&|g;s|\\u003D|=|g' | sort -rn
    printf "\033[1;32m%s\033[0m Links Fetched\n" "Filemoon" 1>&2
}

get_json() {
    case "$provider" in
        miruro)
            miruro_media "$episode_id" "$episode_number" "$translation_type" || {
                [ "$json_output" = true ] && printf '{}\n' && exit 0
                send_notification "Error" "" "" "No sources found for $translation_type"
                exit 1
            }
            if [ "$json_output" = true ]; then
                printf '{\n'
                _mj_first=1
                printf '%s\n' "$links" | while IFS='>' read -r _mj_q _mj_rest; do
                    _mj_q="$(printf '%s' "$_mj_q" | sed 's/[[:space:]]*$//' | cut -d' ' -f1)"
                    _mj_url="${_mj_rest%%|*}"
                    [ -z "$_mj_url" ] && continue
                    [ "$_mj_first" = 1 ] || printf ',\n'
                    _mj_first=0
                    printf '  "%s": "%s"' "$_mj_q" "$_mj_url"
                done
                printf '\n}\n'
                exit 0
            fi
            miruro_select_quality "$quality"
            [ -z "$video_link" ] && exit 1
            [ "$((progress + 1))" -eq "$episodes_total" ] && status="COMPLETED" || status="CURRENT"
            return 0
            ;;
        allanime)
            episode_embed_gql='query ($showId: String!, $translationType: VaildTranslationTypeEnumType!, $episodeString: String!) { episode( showId: $showId translationType: $translationType episodeString: $episodeString ) { episodeString sourceUrls }}'

            query_hash="d405d0edd690624b66baba3068e0edc3ac90f1597d898a1ec8db4e5c43c00fec"
            query_vars="{\"showId\":\"$episode_id\",\"translationType\":\"$translation_type\",\"episodeString\":\"$episode_number\"}"
            query_ext="{\"persistedQuery\":{\"version\":1,\"sha256Hash\":\"$query_hash\"}}"

            encoded_vars=$(printf '%s' "$query_vars" | sed 's/"/%22/g; s/:/%3A/g; s/{/%7B/g; s/}/%7D/g; s/,/%2C/g')
            encoded_ext=$(printf '%s' "$query_ext" | sed 's/"/%22/g; s/:/%3A/g; s/{/%7B/g; s/}/%7D/g; s/,/%2C/g; s/ /%20/g')

            api_url="${allanime_api}/api?variables=${encoded_vars}&extensions=${encoded_ext}"

            json_data="$(curl -e "$allanime_refr" -s -A "$agent" -H "Origin: https://youtu-chan.com" "$api_url")"

            if [ -z "$json_data" ] || ! printf "%s" "$json_data" | grep -q "tobeparsed"; then
                json_data=$(curl -s -X POST "https://api.$allanime_base/api" \
                    -H "User-Agent: Mozilla/5.0" \
                    -H "Content-Type: application/json" \
                    -H "Origin: https://allanime.to" \
                    --data-raw '{"variables":{"showId":"'"$episode_id"'","translationType":"'"$translation_type"'","episodeString":"'"$episode_number"'"},"query":"query ($showId: String!, $translationType: VaildTranslationTypeEnumType!, $episodeString: String!) {    episode(        showId: $showId        translationType: $translationType        episodeString: $episodeString    ) {        episodeString sourceUrls    }}"}')
            fi
            if printf "%s" "$json_data" | grep -q '"tobeparsed"'; then
                blob="$(printf "%s" "$json_data" | sed -nE 's|.*"tobeparsed":"([^"]*)".*|\1|p')"
                json_data="$(decode_tobeparsed "$blob")"
            fi
            ;;
        aniwatch)
            source_id=$(curl -s "https://hianime.to/ajax/v2/episode/servers?episodeId=$episode_id" |
                $sed "s/</\n/g;s/\\\//g" | $sed -nE "s@.*data-type=\"$translation_type\" data-id=\"([0-9]*)\".*@\1@p" | head -1)
            [ -z "$source_id" ] && source_id=$(curl -s "https://aniwatch.to/ajax/v2/episode/servers?episodeId=$episode_id" |
                $sed "s/</\n/g;s/\\\//g" | $sed -nE "s@.*data-type=\"raw\" data-id=\"([0-9]*)\".*@\1@p" | head -1)
            embed_link=$(curl -s "https://hianime.to/ajax/v2/episode/sources?id=$source_id" | $sed -nE "s_.*\"link\":\"([^\"]*)\".*_\1_p")

            # get the juicy links
            parse_embed=$(printf "%s" "$embed_link" | $sed -nE "s_(.*)/embed-(2|4|6)/e-([0-9])/(.*)\?k=1\$_\1\t\2\t\3\t\4_p")
            provider_link=$(printf "%s" "$parse_embed" | cut -f1)
            embed_type=$(printf "%s" "$parse_embed" | cut -f2)
            e_number=$(printf "%s" "$parse_embed" | cut -f3)
            source_id=$(printf "%s" "$parse_embed" | cut -f4)

            json_data=$(curl -s "${provider_link}/embed-${embed_type}/ajax/e-${e_number}/getSources?id=${source_id}" -H "X-Requested-With: XMLHttpRequest")
            ;;
        yugen)
            json_data=$(curl -s 'https://yugenanime.tv/api/embed/' -X POST -H 'X-Requested-With: XMLHttpRequest' --data-raw "id=$episode_id&ac=0")
            ;;
        hdrezka)
            hdrezka_data_and_translation_id
            tmp_season_id=$(curl -s "https://hdrezka.website/${media_type}/${episode_id}.html" -A "uwu" --compressed | sed "s/<li/\n/g" |
                sed -nE "s@.*data-tab_id=\"([0-9]*)\">([^<]*)</li>.*@\2\t\1@p")
            if [ -n "$tmp_season_id" ]; then
                tmp_season_id=$(printf "%s" "$tmp_season_id" | fzf -1 --cycle --reverse --with-nth 1 -d '\t' --header "Choose a season: ")
                [ -z "$tmp_season_id" ] && exit 1
                season_title=$(printf "%s" "$tmp_season_id" | cut -f1)
                season_id=$(printf "%s" "$tmp_season_id" | cut -f2)
            fi
            episode_id=$((progress + 1))
            json_data=$(curl -s -X POST "https://hdrezka.website/ajax/get_cdn_series/" -A "uwu" --data-raw "id=${data_id}&translator_id=${translator_id}&season=${season_id}&episode=${episode_id}&action=get_stream" --compressed)
            ;;
        aniworld)
            anime_link=$(printf "%s" "$episode_info" | cut -f2 | sed 's/\\//g')
            episode=$(curl -s "https://aniworld.to${anime_link}" | sed -nE "s@.*href=\"([^\"]*-$((progress + 1)))\".*data-episode-id=\"[0-9]*\".*title=\"([^\"]*)\".*@\1\t\2@p")
            if [ -z "$episode" ]; then
                send_notification "Error" "Could not find this episode on aniworld"
                exit 1
            fi
            episode_href=$(printf "%s" "$episode" | cut -f1)
            episode_title=$(printf "%s" "$episode" | cut -f2)
            redirect_url=$(curl -s "https://aniworld.to${episode_href}" | sed -nE "s@.*href=\"(/redirect[^\"]*)\".*@\1@p" | head -1)
            video_link=$(curl -sL "https://aniworld.to${redirect_url}" | sed -nE "s@.*\"(.*\.m3u8[^\"]*)\".*@\1@p" | head -1)
            ;;
        crunchyroll)
            if [ -n "$cr_token" ]; then
                video_link=$("$cr_wrapper" --eid "$episode_id" --token "$cr_token")
            else
                video_link=$("$cr_wrapper" --eid "$episode_id" --email "$cr_email" --password "$cr_password")
            fi
            ;;
    esac

    [ -n "$json_data" ] && extract_from_json
}

#### MANGA SCRAPING FUNCTIONS ####
get_chapter_info() {
    manga_provider="mangadex"
    case "$manga_provider" in
        mangadex)
            mangadex_id=$(curl -s "https://raw.githubusercontent.com/bal-mackup/mal-backup/master/anilist/manga/${media_id}.json" | tr -d "\n" | $sed -nE "s@.*\"Mangadex\":[[:space:]{]*\"([^\"]*)\".*@\1@p")
            chapter_info=$(curl -s "https://api.mangadex.org/chapter?manga=$mangadex_id&translatedLanguage[]=en&chapter=$((progress + 1))&includeEmptyPages=0" | $sed "s/}]},/\n/g" |
                $sed -nE "s@.*\"id\":\"([^\"]*)\".*\"chapter\":\"$((progress + 1))\",\"title\":\"([^\"]*)\".*@\1\t\2@p" | head -1)
            ;;
    esac
}

get_manga_json() {
    case "$manga_provider" in
        mangadex)
            json_data=$(curl -s "https://api.mangadex.org/at-home/server/$chapter_id" | $sed "s/\\\//g")
            if [ "$json_output" = true ]; then
                printf "%s\n" "$json_data"
                exit 0
            fi
            mangadex_data_base_url=$(printf "%s" "$json_data" | $sed -nE "s@.*\"baseUrl\":\"([^\"]*)\".*@\1@p")
            mangadex_hash=$(printf "%s" "$json_data" | $sed -nE "s@.*\"hash\":\"([^\"]*)\".*@\1@p")
            image_links=$(printf "%s" "$json_data" | $sed -nE "s@.*data\":\[(.*)\],.*@\1@p" | $sed "s/,/\n/g;s/\"//g")
            if [ -z "$mangadex_data_base_url" ] || [ -z "$mangadex_hash" ] || [ -z "$image_links" ]; then
                send_notification "Jerry" "3000" "" "Error: could not get manga"
                exit 1
            fi
            download_images "$image_links"
            ;;
    esac
}

#### MEDIA FUNCTIONS ####

add_to_history() {
    if [ -n "$percentage_progress" ] && [ "$percentage_progress" -gt 85 ]; then
        if [ -z "$no_anilist" ]; then
            response=$(update_progress "$((progress + 1))" "$media_id" "$status")
            if printf "%s" "$response" | grep -q "errors"; then
                send_notification "Error" "" "" "Could not update progress"
            else
                send_notification "Updated progress to $((progress + 1))/$episodes_total episodes watched" ""
                [ -n "$history" ] && $sed -i "/^$media_id/d" "$history_file" 2>/dev/null
            fi
        else
            if [ -n "$history" ]; then
                if [ $((progress + 1)) -eq "$episodes_total" ]; then
                    $sed -i "/^$media_id/d" "$history_file" 2>/dev/null
                    send_notification "Completed" "" "" "$title"
                else
                    $sed -i "s/^${media_id}\t[0-9/]*\t[0-9:]*/${media_id}\t$((progress + 2))\/${episodes_total}\t00:00:00/" "$history_file"
                    send_notification "Updated progress to $((progress + 1)) episodes watched"
                fi
            else
                printf "%s\t%s/%s\t00:00:00\t%s\n" "$media_id" "$((progress + 2))" "$episodes_total" "$title" >>"$history_file"
                send_notification "Updated progress to $((progress + 1)) episodes watched"
            fi
        fi
    else
        send_notification "Current progress" "" "" "$progress/$episodes_total episodes watched"
        [ -z "$no_anilist" ] && send_notification "Your progress has not been updated"
        if ! grep -q "^$media_id" "$history_file" 2>/dev/null; then
            printf "%s\t%s/%s\t%s\t%s\n" "$media_id" "$((progress + 1))" "$episodes_total" "$stopped_at" "$title" >>"$history_file"
        else
            $sed -i "s/^${media_id}\t[0-9/]*\t[0-9:]*/${media_id}\t$((progress + 1))\/${episodes_total}\t${stopped_at}/" "$history_file" 2>/dev/null
        fi
        send_notification "Stopped at: $stopped_at" "5000"
    fi
}

play_video() {
    case "$provider" in
        aniwatch) displayed_title="$title - Ep $((progress + 1)) $episode_title" ;;
        yugen) displayed_title="$title - Ep $episode_title" ;;
        hdrezka) displayed_title="$episode_title - Ep $((progress + 1))" ;;
        aniworld) displayed_title="$episode_title" ;;
        *) displayed_title="$title - Ep $((progress + 1))" ;;
    esac
    case $player in
        mpv | mpv.exe)
            if [ -f "$history_file" ] && [ -z "$using_number" ]; then
                history=$(grep -E "^${media_id}[[:space:]]*$((progress + 1))" "$history_file")
            elif [ -f "$history_file" ]; then
                history=$(grep -E "^${media_id}[[:space:]]*[0-9/]*" "$history_file")
            fi
            [ -n "$history" ] && resume_from=$(printf "%s" "$history" | cut -f3)
            opts="$player_arguments"
            [ "$provider" = "allanime" ] && opts="$opts --http-header-fields-append=Referer:https://allanime.day/"
            if [ "$provider" = "miruro" ]; then
                [ -n "$miruro_referer" ] && opts="$opts --referrer=${miruro_referer}"
                [ -n "$miruro_origin" ] && opts="$opts --http-header-fields-append=Origin:${miruro_origin}"
                # --demuxer-lavf-format is global: it also applies to the
                # external --sub-file, so forcing "hls" makes mpv reject a
                # perfectly valid ASS/VTT subtitle ("No sub streams in
                # file"). The video playlist is a real #EXTM3U that lavf
                # auto-detects anyway, so only force hls when there's no
                # subtitle to protect.
                [ "$miruro_is_hls" = "1" ] && [ -z "$subs_links" ] && opts="$opts --demuxer-lavf-format=hls"
                [ -n "$miruro_audio_link" ] && opts="$opts --audio-file=${miruro_audio_link}"
            fi
            if [ -n "$resume_from" ]; then
                opts="$opts --start=${resume_from}"
                send_notification "Resuming from" "" "" "$resume_from"
            fi
            if [ -n "$subs_links" ]; then
                send_notification "$title" "4000" "$images_cache_dir/$media_id.jpg" "$title"
                if [ "$discord_presence" = "true" ]; then
                    eval "$presence_script_path" \"$player\" \"${title}\" \"${start_year}\" \"$((progress + 1))\" \"${video_link}\" \"${subs_links}\" ${opts} 2>&1 | tee $tmp_position
                else
                    # mpv only accepts "--opt=value" for sub-file(s);
                    # "--sub-file" "<url>" as two argv entries is a fatal
                    # "option requires parameter" error. Some providers set
                    # subs_arg to the bare flag, others to "--flag=value"
                    # already -- normalize to a single argv entry either way
                    # (and never pass the URL a second time as a stray
                    # playlist item).
                    case "$subs_arg" in
                        *=*) sub_opt="$subs_arg" ;;
                        *) sub_opt="${subs_arg:---sub-file}=$subs_links" ;;
                    esac
                    $player "$video_link" $opts "$sub_opt" --force-media-title="$displayed_title" --msg-level=ffmpeg/demuxer=error 2>&1 | tee $tmp_position
                fi
            else
                send_notification "$title" "4000" "$images_cache_dir/$media_id.jpg" "$title"
                if [ "$discord_presence" = "true" ]; then
                    eval "$presence_script_path" \"$player\" \"${title}\" \"${start_year}\" \"$((progress + 1))\" \"${video_link}\" \"\" ${opts} 2>&1 | tee $tmp_position
                else
                    $player "$video_link" $opts --force-media-title="$displayed_title" --msg-level=ffmpeg/demuxer=error 2>&1 | tee $tmp_position
                fi
            fi
            stopped_at=$($sed -nE "s@.*AV: ([0-9:]*) / ([0-9:]*) \(([0-9]*)%\).*@\1@p" "$tmp_position" | tail -1)
            percentage_progress=$($sed -nE "s@.*AV: ([0-9:]*) / ([0-9:]*) \(([0-9]*)%\).*@\3@p" "$tmp_position" | tail -1)
            add_to_history
            ;;
        *yncpla*) syncplay "$video_link" -- --force-media-title="${title}" >/dev/null 2>&1 ;;
        vlc) vlc --play-and-exit --meta-title="${title}" "$video_link" >/dev/null 2>&1 & ;;
        iina) iina --no-stdin --keep-running --mpv-force-media-title="${title}" "$video_link" >/dev/null 2>&1 & ;;
    esac
    if [ "$player" != "mpv" ] && [ "$player" != "mpv.exe" ]; then
        completed_episode=$(printf "Yes\nNo" | launcher "Have you completed watching this episode? [Y/n] ")
        case "$completed_episode" in
            [Yy]*)
                percentage_progress=100
                add_to_history
                ;;
            *) exit 0 ;;
        esac
    fi
}

read_chapter() {
    # zathura --mode fullscreen
    case "$manga_format" in
        pdf)
            [ -f "$manga_dir/$title/chapter_$((progress + 1))/$title - Chapter $((progress + 1)).pdf" ] || convert_to_pdf
            send_notification "Opening - $title" "1000" "$images_cache_dir/$media_id.jpg" "Chapter: $((progress + 1)) $chapter_title"
            ${manga_opener} "$manga_dir/$title/chapter_$((progress + 1))/$title - Chapter $((progress + 1)).pdf"
            ;;
        image)
            send_notification "Opening - $title" "1000" "$images_cache_dir/$media_id.jpg" "Chapter: $((progress + 1)) $chapter_title"
            ${manga_opener} "$manga_dir/$title/chapter_$((progress + 1))"
            ;;
    esac
    [ "$((progress + 1))" -eq "$chapters_total" ] && status="COMPLETED" || status="CURRENT"
    completed_chapter=$(printf "Yes\nNo" | launcher "Do you want to update progress? [Y/n] ")
    case "$completed_chapter" in
        [Yy]*)
            response=$(update_progress "$((progress + 1))" "$media_id" "$status")
            if printf "%s" "$response" | grep -q "errors"; then
                send_notification "Error" "" "" "Could not update progress"
            else
                send_notification "Updated progress to $((progress + 1))/$chapters_total chapters read" "" "$images_cache_dir/$media_id.jpg"
                progress=$((progress + 1))
            fi
            ;;
        [Nn]*)
            send_notification "Your progress has not been updated"
            ;;
        *) exit 0 ;;
    esac
}

watch_anime() {
    if [ "$sub_or_dub" = "dub" ] || [ "$sub_or_dub" = "sub" ]; then
        translation_type="$sub_or_dub"
    elif [ -z "$translation_type" ]; then
        dub_choice=$(printf "Sub\nDub" | launcher "Would you like to watch Sub or Dub?")
        case "$dub_choice" in
            "Sub")
                translation_type="sub"
                ;;
            "Dub")
                translation_type="dub"
                ;;
            *)
                send_notification "Error" "" "" "Invalid translation type"
                exit 1
                ;;
        esac
    fi

    get_episode_info

    if [ -z "$episode_info" ]; then
        send_notification "Error" "" "" "$title not found"
        exit 1
    fi
    if [ "$provider" != "aniworld" ]; then
        episode_id=$(printf "%s" "$episode_info" | cut -f1)
        episode_title=$(printf "%s" "$episode_info" | cut -f2)
        [ "$provider" = "hdrezka" ] && media_type=$(printf "%s" "$episode_info" | cut -f3)
        if [ "$episode_id" = "$episode_title" ]; then
            episode_title=""
        fi
    fi

    get_json
    [ -z "$video_link" ] && exit 1
    play_video

}

read_manga() {

    get_chapter_info
    if [ -z "$chapter_info" ]; then
        send_notification "Error" "" "" "$title not found"
        exit 1
    fi
    chapter_id=$(printf "%s" "$chapter_info" | cut -f1)
    chapter_title=$(printf "%s" "$chapter_info" | cut -f2)

    get_manga_json
    read_chapter

}

watch_anime_choice() {
    if [ -z "$media_id" ] && [ -z "$no_anilist" ]; then
        get_anime_from_list "CURRENT|REPEATING"
    elif [ -z "$media_id" ]; then
        [ -z "$query" ] && get_input "Search anime: "
        [ -z "$query" ] && exit 1
        search_anime_anilist "$query"
    fi
    if [ -z "$media_id" ] || [ -z "$title" ] || [ -z "$episodes_total" ]; then
        send_notification "Jerry" "" "" "Error, no anime found"
        exit 1
    fi
    send_notification "Loading" "3000" "$images_cache_dir/$media_id.jpg" "$title"
    watch_anime
    [ "$score_on_completion" = true ] && update_score "ANIME" "immediate"
}

read_manga_choice() {
    [ -z "$media_id" ] && get_manga_from_list "CURRENT|REPEATING"
    [ -z "$chapters_total" ] && chapters_total="9999"
    if [ -z "$media_id" ] || [ -z "$title" ] || [ -z "$progress" ]; then
        send_notification "Jerry" "" "" "Error, no manga found"
        exit 1
    fi
    send_notification "Loading" "" "$images_cache_dir/$media_id.jpg" "$title"
    read_manga
    [ "$score_on_completion" = true ] && update_score "MANGA" "immediate"
}

binge() {
    while :; do
        if [ "$1" = "ANIME" ]; then
            watch_anime_choice
            [ -z "$percentage_progress" ] || [ "$percentage_progress" -lt 85 ] && break
            [ $((progress + 1)) = "$episodes_total" ] && break
            if [ $player != mpv ] && [ $player != mpv.exe ]; then
                send_notification "Please only select Yes if you have finished watching the episode" "5000"
                binge_watching=$(printf "Yes\nNo" | launcher "Do you want to keep binge watching? [Y/n] ")

                case $binge_watching in
                    [Nn]*) break ;;
                esac
            fi
            progress=$((progress + 1))
            resume_from=""
        elif [ "$1" = "MANGA" ]; then
            read_manga_choice
            [ $((progress + 1)) = "$chapters_total" ] && break
            case $completed_chapter in
                [Nn]*) break ;;
            esac
        else
            exit 1
        fi
    done
}

main() {
    if [ -z "$no_anilist" ]; then
        check_credentials
        if [ -z "$access_token" ] || [ -z "$user_id" ]; then
            exit 1
        fi
        [ -n "$query" ] && mode_choice="Watch New Anime"
        [ -z "$mode_choice" ] && mode_choice=$(printf "Watch Anime\nRead Manga\nUpdate (Episodes, Status, Score)\nInfo\nWatch New Anime\nRead New Manga" | launcher "Choose an option: ")
    else
        # TODO: implement manga stuff for no_anilist
        [ -n "$query" ] && mode_choice="Watch Anime"
        [ -z "$mode_choice" ] && mode_choice=$(printf "Resume from History\nWatch Anime" | launcher "Choose an option: ")
    fi
    case "$mode_choice" in
        "Watch Anime") binge "ANIME" ;;
        "Read Manga") binge "MANGA" ;;
        "Update (Episodes, Status, Score)")
            update_choice=$(printf "Change Episodes Watched\nChange Chapters Read\nChange Status\nChange Score" | launcher "Choose an option: ")
            case "$update_choice" in
                "Change Episodes Watched") update_episode_from_list ;;
                "Change Chapters Read") update_chapter_from_list ;;
                "Change Status")
                    media_type=$(printf "ANIME\nMANGA" | launcher "Choose a media type: ")
                    [ -z "$media_type" ] && exit 0
                    update_status "$media_type"
                    ;;
                "Change Score")
                    media_type=$(printf "ANIME\nMANGA" | launcher "Choose a media type: ")
                    [ -z "$media_type" ] && exit 0
                    update_score "$media_type"
                    ;;
            esac
            ;;
        # TODO: implement more info features
        "Info")
            if ! command -v "jq" >/dev/null; then
                send_notification "For this feature to work, you must have jq installed."
                exit 1
            fi
            media_type=$(printf "ANIME\nMANGA" | launcher "Choose a media type: ")
            [ -z "$media_type" ] && exit 0
            get_anilist_info "$media_type"
            ;;
        "Watch New Anime")
            [ -z "$query" ] && get_input "Search anime: "
            [ -z "$query" ] && exit 1
            search_anime_anilist "$query"
            [ -z "$progress" ] && progress=0
            [ "$json_output" = true ] || send_notification "Disclaimer" "5000" "" "You need to complete the 1st episode to update your progress"
            binge "ANIME"
            ;;
        "Read New Manga")
            [ -z "$query" ] && get_input "Search manga: "
            [ -z "$query" ] && exit 1
            search_manga_anilist "$query"
            [ -z "$progress" ] && progress=0
            [ "$json_output" = true ] || send_notification "Disclaimer" "5000" "" "You need to complete the 1st chapter to update your progress"
            binge "MANGA"
            ;;
        "Resume from History")
            history_choice=$($sed -n "1h;1!{x;H;};\${g;p;}" "$history_file" 2>/dev/null | nl -w 1 | nth "Choose an entry: ")
            media_id=$(printf "%s" "$history_choice" | cut -f1)
            progress=$(printf "%s" "$history_choice" | cut -f2 | cut -d'/' -f1)
            progress=$((progress - 1))
            episodes_total=$(printf "%s" "$history_choice" | cut -f2 | cut -d'/' -f2)
            resume_from=$(printf "%s" "$history_choice" | cut -f3)
            title=$(printf "%s" "$history_choice" | cut -f4)
            [ -z "$media_id" ] && exit 1
            binge "ANIME"
            ;;
    esac
}

configuration
query=""
# TODO: add an argument for video_providers
while [ $# -gt 0 ]; do
    case "$1" in
        --)
            shift
            query="$*"
            break
            ;;
        -c | --continue) mode_choice="Watch Anime" && shift ;;
        --clear-history | --delete-history)
            while true; do
                printf "This will delete your jerry history. Are you sure? [Y/n] "
                read -r choice
                case $choice in
                    [Yy]* | "")
                        #shellcheck disable=1090
                        [ -f "$config_file" ] && . "$config_file"
                        [ -z "$history_file" ] && history_file="$HOME/.local/share/jerry/jerry_history.txt"
                        rm "$history_file"
                        echo "History deleted."
                        exit 0
                        ;;
                    [Nn]*)
                        return 1
                        ;;
                    *) echo "Please answer yes or no." ;;
                esac
            done
            shift
            ;;
        -d | --discord) discord_presence=true && shift ;;
        --dub) sub_or_dub="dub" && shift ;;
        -e | --edit) edit_configuration ;;
        -h | --help)
            usage && exit 0
            ;;
        -i | --image-preview)
            image_preview=true
            shift
            ;;
        -j | --json)
            json_output=true
            no_anilist=1
            shift
            ;;
        -l | --language)
            subs_language="$2"
            if [ -z "$subs_language" ]; then
                subs_language="english"
                shift
            else
                if [ "${subs_language#-}" != "$subs_language" ]; then
                    subs_language="english"
                    shift
                else
                    subs_language="$(echo "$subs_language" | cut -c2-)"
                    shift 2
                fi
            fi
            ;;
        -n | --number)
            progress=$(($2 - 1))
            using_number=1
            shift 2
            ;;
        --no-anilist) no_anilist=1 && shift ;;
        --search-json)
            headless_mode="search-json"
            shift
            ;;
        --continue-json)
            headless_mode="continue-json"
            shift
            ;;
        --list-json)
            headless_mode="list-json"
            shift
            ;;
        --list-status)
            list_status_filter="$2"
            shift 2
            ;;
        --update-entry-json)
            headless_mode="update-entry-json"
            shift
            ;;
        --set-progress)
            set_progress="$2"
            shift 2
            ;;
        --set-status)
            set_status="$2"
            shift 2
            ;;
        --set-score)
            set_score="$2"
            shift 2
            ;;
        --episodes-json)
            headless_mode="episodes-json"
            shift
            ;;
        --stream-json)
            headless_mode="stream-json"
            shift
            ;;
        --play)
            headless_mode="play"
            shift
            ;;
        --media-id)
            media_id="$2"
            shift 2
            ;;
        --episode-id)
            episode_id="$2"
            shift 2
            ;;
        --episode-number)
            episode_number="$2"
            shift 2
            ;;
        --episodes-total)
            episodes_total="$2"
            shift 2
            ;;
        --translation-type)
            translation_type="$2"
            shift 2
            ;;
        --rofi | --dmenu | --external-menu)
            use_external_menu=true
            shift
            ;;
        -q | --quality)
            quality="$2"
            if [ -z "$quality" ]; then
                quality="1080"
                shift
            else
                if [ "${quality#-}" != "$quality" ]; then
                    quality="1080"
                    shift
                else
                    shift 2
                fi
            fi
            ;;
        -s | --syncplay)
            player="syncplay"
            shift
            ;;
        -u | -U | --update)
            update_script
            ;;
        -v | -V | --version)
            send_notification "Jerry Version: $JERRY_VERSION"
            exit 0
            ;;
        --vlc)
            player="vlc"
            shift
            ;;
        -w | --website)
            provider="$2"
            if [ -z "$provider" ]; then
                provider="allanime"
                shift
            else
                if [ "${provider#-}" != "$provider" ]; then
                    provider="allanime"
                    shift
                else
                    shift 2
                fi
            fi
            ;;
        *)
            if [ "${1#-}" != "$1" ]; then
                query="$query $1"
            else
                query="$query $1"
            fi
            shift
            ;;
    esac
done
# check for update
# check_update "A new update is out. Would you like to update jerry? [Y/n] "
raw_query="$(printf "%s" "$query" | $sed -E 's/^ *//; s/ *$//')"
query="$(printf "%s" "$query" | tr ' ' '-' | $sed "s/^-//g")"
case "$provider" in
    allanime)
        allanime_refr="https://allmanga.to"
        allanime_base="allanime.day"
        allanime_api="https://api.allanime.day"
        allanime_key="$(printf '%s' 'Xot36i3lK3:v1' | openssl dgst -sha256 -binary | od -A n -t x1 | tr -d ' \n')"
        agent="Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:109.0) Gecko/20100101 Firefox/121.0"
        ;;
    miruro)
        miruro_base="https://miruro.cx"
        agent="Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36"
        ;;
    zoro | kaido | aniwatch) provider="aniwatch" ;;
    yugen | yugenanime) provider="yugen" ;;
    hdrezka | rezka) provider="hdrezka" ;;
    crunchyroll | cr) provider="crunchyroll" ;;
    aniworld) provider="aniworld" ;;
    *) send_notification "Invalid provider" && exit 1 ;;
esac
if [ "$image_preview" = true ]; then
    test -d "$images_cache_dir" || mkdir -p "$images_cache_dir"
    if [ "$use_external_menu" = true ]; then
        mkdir -p "/tmp/jerry/applications/"
        [ ! -L "$applications" ] && ln -sf "/tmp/jerry/applications/" "$applications"
    fi
fi

if [ -n "$headless_mode" ]; then
    case "$headless_mode" in
        search-json)
            search_anime_anilist_json "$raw_query"
            exit $?
            ;;
        continue-json)
            continue_watching_json
            exit $?
            ;;
        list-json)
            list_json "$list_status_filter"
            exit $?
            ;;
        update-entry-json)
            update_entry_json
            exit $?
            ;;
        episodes-json)
            episodes_json
            exit $?
            ;;
        stream-json)
            stream_json
            exit $?
            ;;
        play)
            play_headless
            exit $?
            ;;
    esac
fi

main
