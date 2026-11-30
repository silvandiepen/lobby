// SPDX-License-Identifier: MPL-2.0
import type { Database } from "../db/database.ts";

/** An explicit choice wins. Without one, labeled albums and books join the marked folders. */
export function musicSourcesFor(db: Database, chosen: string[] | null): string[] | null {
  if (chosen !== null) return chosen;
  const kids = db
    .all<{ id: string }>("select id from music_source where kids = 1 order by id")
    .map((row) => row.id);
  return kids.length === 0 ? null : kids;
}

export interface MusicScope {
  sources: string[];
  includesLabels: boolean;
}

export function musicScopeFor(db: Database, chosen: string[] | null): MusicScope | null {
  const sources = musicSourcesFor(db, chosen);
  return sources === null ? null : { sources, includesLabels: chosen === null };
}

export type MusicThing = "track" | "album" | "book" | "artist" | "cover";

/** Uses the tracks of an explicitly labeled collection, even from an ordinary folder. */
export const markedAudioTrack = `(
  exists (select 1 from music_album where id = music_track.album_id
          and json_extract(override_json, '$.kidsFriendly') = 1)
  or exists (select 1 from music_book where id = music_track.book_id
             and json_extract(override_json, '$.kidsFriendly') = 1)
)`;

/** Whether a track or something it belongs to is in this listening scope. */
export function inMusicScope(
  db: Database,
  thing: MusicThing,
  id: string,
  scope: MusicScope | null,
): boolean {
  if (scope === null) return true;
  const chosen = JSON.stringify(scope.sources);
  const found = (sql: string): boolean => db.get(sql, [id, chosen]) !== undefined;
  const inChosen = "source_id in (select value from json_each(?2))";
  const trackAllowed = scope.includesLabels ? `(${inChosen} or ${markedAudioTrack})` : inChosen;
  switch (thing) {
    case "track":
      return found(`select 1 as x from music_track where id = ?1 and ${trackAllowed}`);
    case "album":
      return found(
        `select 1 as x from music_track where album_id = ?1 and ${trackAllowed} limit 1`,
      );
    case "book":
      return found(`select 1 as x from music_track where book_id = ?1 and ${trackAllowed} limit 1`);
    case "artist":
      return found(
        `select 1 as x from music_credit
         where artist_id = ?1 and (
           exists (select 1 from music_track where id = music_credit.owner_id and ${trackAllowed})
           or exists (select 1 from music_track where album_id = music_credit.owner_id and ${trackAllowed}))
         limit 1`,
      );
    case "cover":
      return found(
        `select 1 as x where exists (select 1 from music_image where id = ?1 and ${inChosen})
           or exists (select 1 from music_track where id = ?1 and ${trackAllowed})
           ${
             scope.includesLabels
               ? `or exists (
             select 1 from music_track where cover_id = ?1 and ${markedAudioTrack})
             or exists (select 1 from music_album where cover_id = ?1
                        and json_extract(override_json, '$.kidsFriendly') = 1)
             or exists (select 1 from music_book where cover_id = ?1
                        and json_extract(override_json, '$.kidsFriendly') = 1)`
               : ""
           }`,
      );
  }
}

/** Scoped devices rebuild when labels can change which rows they may see. */
export function musicScopeKey(db: Database, scope: MusicScope | null): string {
  if (scope === null) return "";
  const sources = [...scope.sources].sort();
  if (!scope.includesLabels) return JSON.stringify(sources);
  return JSON.stringify([sources, db.getMeta("kids_music_labels_revision") ?? "0"]);
}
