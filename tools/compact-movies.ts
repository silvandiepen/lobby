// SPDX-License-Identifier: MPL-2.0
// Generate linked download editions on the server, outside the original media folders.
import { spawnSync } from "node:child_process";
import { mkdirSync, existsSync, statSync, renameSync } from "node:fs";
import { basename, dirname, extname, join, resolve } from "node:path";
import { DatabaseSync } from "node:sqlite";
import { pathToFileURL } from "node:url";

const home = join(process.env.HOME!, "lobby");
const output = join(home, "offline-versions");
const edition = "Offline 720p";
const maxBytes = 1_000_000_000;
const titles = process.argv.slice(2).filter((arg) => arg !== "--dry-run");
if (titles.length === 0) throw new Error("Pass movie titles as Title|Year.");
const dryRun = process.argv.includes("--dry-run");
const { parseMediaPath } = await import(pathToFileURL(join(home, "app/src/library/parse.ts")).href);
const db = new DatabaseSync(join(home, "data/lobby.db"), { readOnly: true });
const find = db.prepare(`select asset.rel_path as path, source.path as root, source.hint as hint,
  item.id as itemId, item_asset.part as part
  from item join item_asset on item_asset.item_id=item.id
  join asset on asset.id=item_asset.asset_id join source on source.id=asset.source_id
  where lower(item.title)=lower(?) and item.year=? and item.kind='movie'
  and item_asset.role='main' and coalesce(item_asset.edition,'')<>?
  and asset.available=1 and source.available=1 order by asset.size desc`);
interface MovieAsset {
  path: string;
  root: string;
  hint: string;
  itemId: string;
  part: number | null;
}
interface Probe {
  streams: {
    index: number;
    codec_type: string;
    codec_name: string;
    width?: number;
    height?: number;
  }[];
  format: { duration: string };
}
function probe(file: string): Probe {
  const result = spawnSync(
    "ffprobe",
    ["-v", "error", "-show_streams", "-show_format", "-of", "json", file],
    { encoding: "utf8", stdio: ["ignore", "pipe", "ignore"] },
  );
  if (result.status !== 0) throw new Error("Could not probe movie.");
  return JSON.parse(result.stdout);
}
function valid(file: string, seconds: number): boolean {
  if (!existsSync(file) || statSync(file).size > maxBytes) return false;
  const result = probe(file);
  const video = result.streams.find((stream) => stream.codec_type === "video");
  return (
    video?.codec_name === "h264" &&
    (video.width ?? 0) <= 1280 &&
    (video.height ?? 0) <= 720 &&
    Math.abs(Number(result.format.duration) - seconds) < 3 &&
    result.streams.some((stream) => stream.codec_type === "audio")
  );
}

const plans = titles.map((argument) => {
  const [title, year] = argument.split("|");
  const rows = find.all(title!, Number(year), edition) as unknown as MovieAsset[];
  if (new Set(rows.map((row) => row.itemId)).size !== 1 || rows.some((row) => row.part !== null))
    throw new Error("Choose an unambiguous, single-file movie.");
  const row = rows[0]!;
  const original = parseMediaPath(row.path, row.hint);
  const stem = basename(row.path, extname(row.path))
    .replace(/\{edition-[^}]+\}/gi, "")
    .trim();
  const relative = join("zz-offline", dirname(row.path), `${stem} {edition-${edition}}.mp4`);
  const alternate = parseMediaPath(relative, "movies");
  if (
    alternate.kind !== "movie" ||
    original.kind !== "movie" ||
    original.title !== alternate.title ||
    original.year !== alternate.year ||
    alternate.edition !== edition
  ) {
    throw new Error("The alternative does not identify the same movie.");
  }
  const target = resolve(output, relative);
  if (!target.startsWith(output + "/")) throw new Error("Invalid output path.");
  return { source: join(row.root, row.path), target };
});
db.close();

for (const [index, plan] of plans.entries()) {
  const source = probe(plan.source);
  const seconds = Number(source.format.duration);
  const audio = source.streams.filter((stream) => stream.codec_type === "audio");
  const budget = Math.floor((900_000_000 * 8) / seconds / 1000) - audio.length * 112;
  if (!Number.isFinite(seconds) || seconds <= 0 || budget < 250 || audio.length === 0) {
    throw new Error("The movie cannot fit the requested size with all its audio tracks.");
  }
  console.log(
    `Movie ${index + 1}/${plans.length}: ${Math.round(seconds / 60)} min, ${audio.length} audio tracks, ${budget} kbps video.`,
  );
  if (dryRun) continue;
  if (valid(plan.target, seconds)) {
    console.log("Already prepared.");
    continue;
  }
  if (existsSync(plan.target)) throw new Error("An existing output did not pass verification.");
  mkdirSync(dirname(plan.target), { recursive: true });
  const temp = plan.target + ".partial";
  const textSubtitles = source.streams.filter(
    (stream) =>
      stream.codec_type === "subtitle" &&
      ["subrip", "ass", "ssa", "mov_text", "webvtt"].includes(stream.codec_name),
  );
  for (const factor of [1, 0.85]) {
    const kbps = Math.floor(budget * factor);
    const result = spawnSync(
      "ffmpeg",
      [
        "-hide_banner",
        "-nostdin",
        "-y",
        "-threads",
        "2",
        "-i",
        plan.source,
        "-map",
        "0:v:0",
        "-map",
        "0:a?",
        ...textSubtitles.flatMap((stream) => ["-map", `0:${stream.index}`]),
        "-filter_threads",
        "1",
        "-vf",
        "scale=1280:720:force_original_aspect_ratio=decrease:force_divisible_by=2",
        "-c:v",
        "libx264",
        "-preset",
        "veryfast",
        "-threads:v",
        "2",
        "-pix_fmt",
        "yuv420p",
        "-b:v",
        `${kbps}k`,
        "-maxrate",
        `${Math.floor(kbps * 1.3)}k`,
        "-bufsize",
        `${kbps * 2}k`,
        "-c:a",
        "aac",
        "-ac",
        "2",
        "-b:a",
        "112k",
        "-c:s",
        "mov_text",
        "-movflags",
        "+faststart",
        "-f",
        "mp4",
        temp,
      ],
      { stdio: "ignore" },
    );
    if (result.status !== 0) throw new Error("The encoder failed.");
    if (valid(temp, seconds)) {
      renameSync(temp, plan.target);
      console.log(`Ready: ${Math.round(statSync(plan.target).size / 1e6)} MB.`);
      break;
    }
  }
  if (!existsSync(plan.target))
    throw new Error("The output did not meet the size or playback check.");
}
