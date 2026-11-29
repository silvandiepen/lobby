#!/bin/bash
# SPDX-License-Identifier: MPL-2.0
# A small invented library for children, made with ffmpeg: two film soundtracks of synthesised
# tones with drawn covers, and two read-along stories. Every title and picture is made up; nothing
# is a real song or story. About a megabyte in all.
#
#   make-kids-library.sh <folder>    writes <folder>/Songs and <folder>/Stories
#
# Mark the folders for the children (D-073) with the hints "music" and "audiobooks":
#
#   { "path": "<folder>/Songs", "name": "Kids Music", "hint": "music", "group": "Kids" },
#   { "path": "<folder>/Stories", "name": "Kids Stories", "hint": "audiobooks", "group": "Kids" }

set -euo pipefail

OUT="${1:?Usage: make-kids-library.sh <folder>}"
FFMPEG="${FFMPEG:-$(command -v ffmpeg)}" || { echo "ffmpeg was not found." >&2; exit 1; }
[ -f "${OUT}/.complete" ] && exit 0
SONGS="${OUT}/Songs"
STORIES="${OUT}/Stories"
rm -rf "${SONGS}" "${STORIES}"
mkdir -p "${SONGS}" "${STORIES}"

cover() { # path c0 c1 c2 c3 type seed
  mkdir -p "$(dirname "$1")"
  "${FFMPEG}" -v error -y -f lavfi \
    -i "gradients=s=600x600:c0=$2:c1=$3:c2=$4:c3=$5:n=4:type=$6:seed=$7:speed=0.02:d=1" \
    -vf "noise=alls=6:allf=u" -frames:v 1 -q:v 3 "$1"
}

tune() { # seconds root pattern
  local step="pow(2,(mod(floor(t*3)*$3,7)*2-mod(floor(t*3)*$3,3))/12)"
  echo "aevalsrc=exprs='0.25*exp(-3*mod(t*3,1))*sin(2*PI*$2*${step}*t)|0.25*exp(-3*mod(t*3,1))*sin(2*PI*$2*${step}*t+0.4)':s=44100:d=$1"
}

album() { # folder artist album cover-colours… -- titles…
  local folder="$1" artist="$2" name="$3" year="$4" root="$5"
  shift 5
  local n=0
  for title in "$@"; do
    n=$((n + 1))
    "${FFMPEG}" -v error -y -f lavfi -i "$(tune $((10 + n * 2)) $((root + n * 17)) $((n + 2)))" -c:a libmp3lame -q:a 6 \
      -metadata "title=${title}" -metadata "artist=${artist}" -metadata "album_artist=${artist}" \
      -metadata "album=${name}" -metadata "date=${year}" -metadata "genre=Soundtrack" -metadata "track=${n}" \
      "${folder}/0${n} ${title}.mp3"
  done
}

mkdir -p "${SONGS}/Lantern Pictures/The Sleepy Fawn (1942)" "${SONGS}/Lantern Pictures/Pirates of Puddle Cove (1953)"
cover "${SONGS}/Lantern Pictures/The Sleepy Fawn (1942)/cover.jpg" 0x2d6a4f 0x95d5b2 0xd8f3dc 0xf4a261 1 71
cover "${SONGS}/Lantern Pictures/Pirates of Puddle Cove (1953)/cover.jpg" 0x03045e 0x0077b6 0x90e0ef 0xffd166 3 73
album "${SONGS}/Lantern Pictures/The Sleepy Fawn (1942)" "Lantern Pictures" "The Sleepy Fawn" 1942 230 \
  "Little Hooves" "Morning in the Meadow" "The Owl's Lullaby"
album "${SONGS}/Lantern Pictures/Pirates of Puddle Cove (1953)" "Lantern Pictures" "Pirates of Puddle Cove" 1953 260 \
  "Splash Splash Hooray" "The Duck Captain" "Treasure Under the Bridge" "Home Before Bedtime"

story() { # name author reader seconds root pattern colours…
  local name="$1" author="$2" seconds="$4" root="$5" pattern="$6"
  shift 6
  local dir="${STORIES}/${author}/${name}"
  mkdir -p "${dir}"
  cover "${dir}/cover.jpg" "$@"
  "${FFMPEG}" -v error -y -f lavfi -i "$(tune "${seconds}" "${root}" "${pattern}")" -i "${dir}/cover.jpg" \
    -map 0:a -map 1:v -c:a aac -b:a 64k -ac 1 -c:v copy -disposition:v:0 attached_pic \
    -metadata "title=${name}" -metadata "album=${name}" -metadata "artist=${author}" -metadata "album_artist=${author}" \
    -metadata "narrator=$3" -metadata "genre=Children's Fiction" -metadata "date=2019" \
    -f ipod "${dir}/${name}.m4b"
  rm -f "${dir}/cover.jpg.tmp"
}

story "The Brave Little Teapot" "Ada Penhallow" "Tom Wren" 40 196 3 0x7b2cbf 0xc77dff 0xe0aaff 0xffd6a5 0 77
story "Moon Bear Goes to Sleep" "Ada Penhallow" "Tom Wren" 36 174 5 0x14213d 0x3a506b 0xcaf0f8 0xf4d58d 2 79

touch "${OUT}/.complete"
echo "An invented library for children is in ${OUT}."
