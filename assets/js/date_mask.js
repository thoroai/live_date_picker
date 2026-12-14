/**
 * Masks text typed into a date picker input, part by part, from the spec the
 * server builds with `LiveDatePicker.Pattern.mask_spec/4`:
 *
 *   {t: "num", len, pad, max, clamp, pm, century}
 *                               digits; done at `len` digits, at a separator,
 *                               or once another digit would pass `max`;
 *                               `clamp` lowers a value past `max` to it;
 *                               `pm` marks a 12-hour field, which reads 13 to
 *                               23 as the afternoon hour and fills in PM;
 *                               `century` is the year a short year is near
 *   {t: "name", options, number, meridiem}
 *                               a name, completed from a unique prefix;
 *                               `number` also takes its position as digits;
 *                               `meridiem` marks AM/PM, filled in after an
 *                               afternoon hour
 *   {t: "lit", v}               literal text, inserted for the user
 */

// Spaces and dots are dropped too, so "pm", "p.m." and the "p. m." written
// with a narrow no-break space all match.
const normalize = (text) =>
  text
    .normalize("NFD")
    .replace(/[\p{M}\s.]/gu, "")
    .toLowerCase();

const words = (text) => text.match(/\p{L}[\p{L}\p{M}.]*/gu) ?? [];

/**
 * The index of the name `typed` spells: an exact match, the only name it
 * begins, or the only abbreviation it spells out ("decembre" for "déc.").
 */
export const matchName = (options, typed) => {
  const wanted = normalize(typed);
  const names = options.map(normalize);
  const only = (test) => {
    const hits = names.flatMap((name, i) => (test(name) ? [i] : []));
    return hits.length === 1 ? hits[0] : -1;
  };
  const exact = names.indexOf(wanted);
  if (exact !== -1) return exact;
  const begun = only((name) => name.startsWith(wanted));
  if (begun !== -1) return begun;
  return only((name) => wanted.startsWith(name));
};

// A one or two digit year read as the year within 80 years back and 20 ahead
// of `thisYear`, the server's, as `Pattern.parse/4` reads it.
const nearYear = (shortYear, thisYear) => {
  const year = Math.floor(thisYear / 100) * 100 + shortYear;
  return year > thisYear + 20 ? year - 100 : year;
};

// Takes one part's value from the front of `piece`, the run of digits or
// letters the user typed. Returns the text to show and whether the part is
// done, plus whatever of the piece is left for the next part. A name waits
// for the user to move on before completing, so further letters of it are
// not mistaken for the next part; the last part completes straight away.
const takePart = (part, piece, moreTyped, lastField) => {
  const digits = /^\d+/.exec(piece)?.[0];

  if (part.t === "num" || (part.t === "name" && part.number && digits)) {
    if (digits === undefined) return null;
    const len = part.t === "num" ? part.len : 2;
    const max = part.t === "num" ? part.max : part.options.length;
    // A 12-hour field takes 13 to 23 too, as the afternoon hour less 12.
    const limit = part.pm ? 23 : max;
    const typed = digits.slice(0, len);
    const rest = piece.slice(typed.length);
    const done =
      typed.length === len || rest !== "" || moreTyped || +typed * 10 > limit;
    if (!done) return { text: typed, done, rest };
    const value = part.clamp && +typed > limit ? String(limit) : typed;
    if (part.t === "name") {
      const name = part.options[+value - 1];
      return name ? { text: name, done, rest } : null;
    }
    if (part.century && value.length <= 2) {
      return { text: String(nearYear(+value, part.century)), done, rest };
    }
    const pad = (v) => (part.pad ? v.padStart(len, "0") : v);
    // An afternoon hour shows as typed until AM/PM is filled in, so the next
    // keystroke, which masks the shown text again, still reads it as one.
    const pmText =
      part.pm && +value > max ? pad(String(+value - 12)) : undefined;
    return { text: pad(value), done, rest, pmText };
  }

  if (digits !== undefined) return null;
  const index = matchName(part.options, piece);
  return index === -1 || !(moreTyped || lastField)
    ? { text: piece, done: false, rest: "" }
    : { text: part.options[index], done: true, rest: "" };
};

/**
 * Reformats `text` to fit `spec`. Returns the masked text, whether every part
 * is filled in, and `rest`: the labels of what is still to type, to show
 * after the text.
 *
 * @returns {{text: string, complete: boolean, rest: string}}
 */
export const maskText = (spec, text) => {
  // Runs of digits, and names: a dot belongs to a name ("déc.") only after a
  // letter, so a "." typed as a separator still separates.
  const pieces = [...text.matchAll(/\d+|\p{L}[\p{L}\p{M}.]*/gu)].map(
    (match) => ({ v: match[0], at: match.index })
  );
  // A separator typed after the last piece moves on from it, like "1/".
  const endsWithSeparator =
    pieces.length > 0 && !text.endsWith(pieces.at(-1).v);
  let out = "";
  let pendingLiteral = "";
  // An afternoon hour a 12-hour field took: where its text sits in `out`, and
  // the 12-hour text it becomes once PM is filled in.
  let afternoon = null;

  // Puts the separators after the part at `index` in place, so the next part
  // starts where the user expects.
  const finish = (index) => {
    let next = index + 1;
    while (next < spec.length && spec[next].t === "lit") {
      out += spec[next].v;
      next += 1;
    }
    return next === spec.length
      ? { text: out, complete: true, rest: "" }
      : { text: out, complete: false, rest: restHint(spec, next, "") };
  };

  for (const [index, part] of spec.entries()) {
    if (part.t === "lit") {
      pendingLiteral += part.v;
      // The literal's own words, like "de" in "d 'de' MMMM", are skipped so
      // the next part does not take them as its value.
      for (const word of words(part.v)) {
        if (pieces.length > 0 && normalize(pieces[0].v) === normalize(word)) {
          pieces.shift();
        }
      }
      continue;
    }
    if (afternoon && part.meridiem) {
      if (pieces.length > 0 && !/^\d/.test(pieces[0].v)) pieces.shift();
      const { at, length, pmText } = afternoon;
      out = out.slice(0, at) + pmText + out.slice(at + length);
      out += pendingLiteral + part.options[1];
      pendingLiteral = "";
      if (pieces.length === 0) return finish(index);
      continue;
    }
    // Nothing left for this part. Past a part, the literal before it is kept:
    // the user typed its words, as "8 de " in "d 'de' MMMM".
    if (pieces.length === 0) {
      const keep = out === "" ? "" : pendingLiteral;
      return {
        text: out + keep,
        complete: false,
        rest: pendingLiteral.slice(keep.length) + restHint(spec, index, ""),
      };
    }

    const lastField = !spec.slice(index + 1).some((p) => p.t !== "lit");
    const taken = takePart(
      part,
      pieces[0].v,
      pieces.length > 1 || endsWithSeparator,
      lastField
    );
    // A piece no part can take is masked as if it was never typed, so it
    // cannot end the part before it either.
    if (taken === null) return maskText(spec, text.slice(0, pieces[0].at));

    out += pendingLiteral + taken.text;
    pendingLiteral = "";
    if (taken.pmText) {
      const { text, pmText } = taken;
      afternoon = { at: out.length - text.length, length: text.length, pmText };
    }
    if (!taken.done) {
      return {
        text: out,
        complete: false,
        rest: restHint(spec, index, taken.text),
      };
    }

    if (taken.rest === "") pieces.shift();
    else {
      const { v, at } = pieces[0];
      pieces[0] = { v: taken.rest, at: at + v.length - taken.rest.length };
    }

    const nextField = spec.slice(index + 1).find((p) => p.t !== "lit");
    if (pieces.length === 0 && !(afternoon && nextField?.meridiem)) {
      return finish(index);
    }
  }

  return { text: out, complete: true, rest: "" };
};

// The labels of the parts from `index` on, as a preview of what is left to
// type. A number partly typed keeps the rest of its label ("1" of "MM" leaves
// "M"); a name partly typed leaves nothing of its own.
const restHint = (spec, index, typed) => {
  const [current, ...after] = spec.slice(index);
  const currentRest =
    typed === ""
      ? current.label
      : current.t === "num"
        ? current.label.slice(typed.length)
        : "";
  return (
    currentRest + after.map((p) => (p.t === "lit" ? p.v : p.label)).join("")
  );
};

/**
 * The text left by a backspace at the end of `text` when it ends in
 * separators the mask put in: those separators and the character before
 * them, so the backspace reaches into the last part. `null` leaves the
 * backspace to the browser.
 */
export const deleteBack = (spec, text) => {
  // The literals the mask put in after a part go whole, words and all, as
  // walking back one character at a time stops inside them: "8 d" of "8 de "
  // masks to more.
  for (const [index, part] of spec.entries()) {
    let run = "";
    for (let next = index + 1; spec[next]?.t === "lit"; next += 1) {
      run += spec[next].v;
    }
    const before = text.slice(0, text.length - run.length);
    if (
      part.t !== "lit" &&
      /\p{L}/u.test(run) &&
      before !== "" &&
      text.endsWith(run)
    ) {
      return before.slice(0, -1);
    }
  }

  let end = text.length;
  while (end > 0 && maskText(spec, text.slice(0, end - 1)).text === text) {
    end -= 1;
  }
  return end === text.length ? null : text.slice(0, end - 1);
};
