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
