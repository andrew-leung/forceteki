// Preview cards the official card API has published before finishing their records (part of the swu fork).

import type { IApiPrinting } from './officialApi';

/**
 * Drops the printings of card records that have no cardUID, in a set with no release date. The official site publishes
 * preview cards before their records are finished: no cardUID, and no power, HP or arena (Kylo Ren, Force Majeure
 * and Rey, All the Jedi, in Legacy of Skywalker, December 2026). Such a card comes from its mock in
 * scripts/mockdata.js, if it has one, until the record is finished. A record without a cardUID in a released set still
 * fails the run (mapCard): that would mean the API has changed.
 */
export function skipUnfinishedPreviews(printings: IApiPrinting[], notes: string[]): IApiPrinting[] {
    const kept = printings.filter((printing) => {
        if (printing.card.cardUID || printing.set.releaseDate != null) {
            return true;
        }

        const { title, subtitle } = printing.card;
        notes.push(`${printing.set.code} ${printing.cardNumber} (${title}${subtitle ? ' | ' + subtitle : ''}) skipped: an unfinished preview record, with no cardUID, in a set with no release date. Its mock in scripts/mockdata.js, if any, stands in for it`);
        return false;
    });

    const skipped = printings.length - kept.length;
    if (skipped > 0) {
        console.log(`skipped ${skipped} printing(s) of unfinished preview cards (see Notes)`);
    }

    return kept;
}
