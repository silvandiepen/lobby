// SPDX-License-Identifier: MPL-2.0
import type { Database } from "../db/database.ts";

/**
 * The music libraries a child hears. A grown-up's explicit choice wins (`chosen`). Without one the
 * child hears the folders marked for the children, when the household has any (null: all of
 * them, as before folders could be marked).
 */
export function musicSourcesFor(db: Database, chosen: string[] | null): string[] | null {
  if (chosen !== null) return chosen;
  const kids = db
    .all<{ id: string }>("select id from music_source where kids = 1 order by id")
    .map((row) => row.id);
  return kids.length === 0 ? null : kids;
}

/** Whether the household has a music or audiobook folder marked for the children. */
export function hasKidsMusic(db: Database): boolean {
  return db.get("select 1 as x from music_source where kids = 1 limit 1") !== undefined;
}

/** What a music id names, for the checks below. */
export type MusicThing = "track" | "album" | "book" | "artist" | "cover";

/**
 * Whether something of the music library is in one of these folders (null: all of them). A song
 * is by its own folder, an album or a book by any of its songs, an artist by any album or song
 * it is credited on, a cover by the folder of its picture or of the song it is taken from.
 */
export function inSources(
  db: Database,
  thing: MusicThing,
  id: string,
  sources: string[] | null,
): boolean {
  if (sources === null) return true;
  const chosen = JSON.stringify(sources);
  const found = (sql: string): boolean => db.get(sql, [id, chosen]) !== undefined;
  const inChosen = "source_id in (select value from json_each(?2))";
  switch (thing) {
    case "track":
      return found(`select 1 as x from music_track where id = ?1 and ${inChosen}`);
    case "album":
      return found(`select 1 as x from music_track where album_id = ?1 and ${inChosen} limit 1`);
    case "book":
      return found(`select 1 as x from music_track where book_id = ?1 and ${inChosen} limit 1`);
    case "artist":
      return found(
        `select 1 as x from music_credit
         where artist_id = ?1 and (
           owner_id in (select id from music_track where ${inChosen})
           or owner_id in (select album_id from music_track where album_id is not null and ${inChosen}))
         limit 1`,
      );
    case "cover":
      return found(
        `select 1 as x where exists (select 1 from music_image where id = ?1 and ${inChosen})
           or exists (select 1 from music_track where id = ?1 and ${inChosen})`,
      );
  }
}

/** Tells a child's folders apart from another's, so a cursor from one is not used for the other. */
export function sourcesKey(sources: string[] | null): string {
  return sources === null ? "" : JSON.stringify([...sources].sort());
}
