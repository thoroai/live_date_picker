import { afterEach, beforeEach, describe, test, expect, vi } from "vitest";

import { deleteBack, maskText, matchName } from "./date_mask";

const months = [
  "janv.",
  "févr.",
  "mars",
  "avr.",
  "mai",
  "juin",
  "juil.",
  "août",
  "sept.",
  "oct.",
  "nov.",
  "déc.",
];

const lit = (v) => ({ t: "lit", v });
const num = (len, max, label, pad = true) => ({
  t: "num",
  len,
  pad,
  max,
  label,
});
// A four digit year, as `Pattern.mask_spec/4` describes one in 2026.
const year = () => ({
  t: "num",
  len: 4,
  pad: false,
  max: 9999,
  century: 2026,
  label: "YYYY",
});

// MM/dd/yyyy hh:mm aa
const numeric = [
  num(2, 12, "MM"),
  lit("/"),
  num(2, 31, "DD"),
  lit("/"),
  year(),
  lit(" "),
  { ...num(2, 12, "hh"), clamp: true, pm: true },
  lit(":"),
  num(2, 59, "mm"),
  lit(" "),
  {
    t: "name",
    options: ["AM", "PM"],
    number: false,
    meridiem: true,
    label: "AM/PM",
  },
];

// MM/dd/yyyy HH:mm
const military = [
  ...numeric.slice(0, 6),
  { ...num(2, 23, "HH"), clamp: true },
  lit(":"),
  num(2, 59, "mm"),
];

// d MMM y
const named = [
  num(2, 31, "DD", false),
  lit(" "),
  { t: "name", options: months, number: true, label: "Month" },
  lit(" "),
  year(),
];

describe("maskText", () => {
  test("splits a run of digits into parts and inserts the separators", () => {
    expect(maskText(numeric, "12082026")).toMatchObject({
      text: "12/08/2026 ",
      complete: false,
    });
  });

  test("finishes a part a further digit could not extend", () => {
    expect(maskText(numeric, "4")).toMatchObject({
      text: "04/",
      complete: false,
    });
  });

  test("waits on a digit that could still grow", () => {
    expect(maskText(numeric, "1")).toMatchObject({
      text: "1",
      complete: false,
    });
  });

  test("reads a 24-hour afternoon hour in a 12-hour field, and fills in PM", () => {
    expect(maskText(numeric, "13/08/2026 17").text).toBe("13/08/2026 17:");
    expect(maskText(numeric, "12/08/2026 15:30")).toMatchObject({
      text: "12/08/2026 03:30 PM",
      complete: true,
    });
    expect(maskText(numeric, "12/08/2026 15:30 a").text).toBe(
      "12/08/2026 03:30 PM"
    );
  });

  test("keeps 12 in a 12-hour field for AM/PM to settle", () => {
    expect(maskText(numeric, "12/08/2026 12:30")).toMatchObject({
      text: "12/08/2026 12:30 ",
      complete: false,
    });
  });

  test("lowers an hour past the day's last to it", () => {
    expect(maskText(numeric, "12/08/2026 25:30").text).toBe(
      "12/08/2026 11:30 PM"
    );
    expect(maskText(military, "12/08/2026 25:30").text).toBe(
      "12/08/2026 23:30"
    );
  });

  test("ends a part early at a separator the user typed", () => {
    expect(maskText(numeric, "1/8/")).toMatchObject({
      text: "01/08/",
      complete: false,
    });
  });

  test("drops a letter typed where a number belongs without ending the number", () => {
    expect(maskText(numeric, "1a")).toMatchObject({
      text: "1",
      complete: false,
    });
  });

  test("drops digits a name cannot take and keeps what came before", () => {
    expect(maskText(numeric, "12/08/2026 05:30 1")).toMatchObject({
      text: "12/08/2026 05:30 ",
      complete: false,
    });
  });

  test("is complete once AM or PM is chosen", () => {
    expect(maskText(numeric, "12/08/2026 05:30 p")).toMatchObject({
      text: "12/08/2026 05:30 PM",
      complete: true,
    });
  });

  test("reads a dot as a separator between digits", () => {
    const dotted = [
      num(2, 31, "DD"),
      lit("."),
      num(2, 12, "MM"),
      lit("."),
      year(),
    ];
    expect(maskText(dotted, "08.1")).toMatchObject({
      text: "08.1",
      complete: false,
    });
    expect(maskText(dotted, "08.12.2026")).toMatchObject({
      text: "08.12.2026",
      complete: true,
    });
  });

  test("ends a part at a separator typed last", () => {
    expect(maskText(numeric, "1/")).toMatchObject({
      text: "01/",
      complete: false,
    });
  });

  test("waits for the user to move on before completing a month name", () => {
    expect(maskText(named, "8 dec")).toMatchObject({
      text: "8 dec",
      complete: false,
    });
  });

  test("completes a month name from a prefix without accents", () => {
    expect(maskText(named, "8 dec ")).toMatchObject({
      text: "8 déc. ",
      complete: false,
    });
  });

  test("takes a whole month name for its abbreviation", () => {
    expect(maskText(named, "8 decembre 2026")).toMatchObject({
      text: "8 déc. 2026",
      complete: true,
    });
  });

  test("keeps an ambiguous prefix as typed", () => {
    expect(maskText(named, "8 ju")).toMatchObject({
      text: "8 ju",
      complete: false,
    });
  });

  test("turns a month number into its name", () => {
    expect(maskText(named, "8 12 2026")).toMatchObject({
      text: "8 déc. 2026",
      complete: true,
    });
  });

  test("skips the words of a literal it put in", () => {
    const spec = [
      num(2, 31, "DD", false),
      lit(" de "),
      { t: "name", options: months, number: true, label: "Mes" },
      lit(" de "),
      year(),
    ];
    expect(maskText(spec, "3 de déc")).toMatchObject({ text: "3 de déc" });
    expect(maskText(spec, "3 de déc. de 2026")).toMatchObject({
      text: "3 de déc. de 2026",
      complete: true,
    });
  });

  test("types on past a letter separator", () => {
    const spec = [
      year(),
      lit("-"),
      num(2, 12, "MM"),
      lit("-"),
      num(2, 31, "DD"),
      lit("T"),
      num(2, 23, "HH"),
    ];
    expect(maskText(spec, "2026-12-03T09")).toMatchObject({
      text: "2026-12-03T09",
      complete: true,
    });
  });
});

describe("maskText rest", () => {
  test("is the whole hint before anything is typed", () => {
    expect(maskText(numeric, "").rest).toBe("MM/DD/YYYY hh:mm AM/PM");
  });

  test("keeps the rest of a number's label while it is typed", () => {
    expect(maskText(numeric, "12/0").rest).toBe("D/YYYY hh:mm AM/PM");
  });

  test("starts at the next part after a finished one", () => {
    expect(maskText(numeric, "4").rest).toBe("DD/YYYY hh:mm AM/PM");
  });

  test("drops a name's label once the user starts it", () => {
    expect(maskText(named, "8 dec").rest).toBe(" YYYY");
  });

  test("is empty once every part is typed", () => {
    expect(maskText(named, "8 12 2026").rest).toBe("");
  });
});

describe("maskText short years", () => {
  beforeEach(() => {
    vi.useFakeTimers();
    vi.setSystemTime(new Date(2026, 11, 1));
  });

  afterEach(() => vi.useRealTimers());

  test("fills out two digits ended by a separator to a year near today", () => {
    expect(maskText(numeric, "12/08/26 ").text).toBe("12/08/2026 ");
    expect(maskText(numeric, "12/08/47 ").text).toBe("12/08/1947 ");
  });

  test("fills out one digit too", () => {
    expect(maskText(numeric, "12/08/6 ").text).toBe("12/08/2006 ");
  });

  test("leaves a short year alone while it is still being typed", () => {
    expect(maskText(numeric, "12/08/20").text).toBe("12/08/20");
  });
});

// Masks `keys` one at a time, each on the text the last one left, as the
// Calendar hook does while the user types at the end of the input.
const typeKeys = (spec, keys) =>
  [...keys].reduce((value, key) => maskText(spec, value + key).text, "");

// d 'de' MMMM 'de' y
const spelled = [
  num(2, 31, "DD", false),
  lit(" de "),
  { t: "name", options: months, number: true, label: "Mes" },
  lit(" de "),
  year(),
];

describe("maskText key by key", () => {
  test("fills in PM after an afternoon hour typed a key at a time", () => {
    expect(typeKeys(numeric, "12/08/2026 15:3")).toBe("12/08/2026 15:3");
    expect(typeKeys(numeric, "12/08/2026 15:30")).toBe("12/08/2026 03:30 PM");
  });

  test("keeps a literal's words when the user types its separator too", () => {
    expect(typeKeys(spelled, "3 de déc 2026")).toBe("3 de déc. de 2026");
    expect(typeKeys(spelled, "3 12 2026")).toBe("3 de déc. de 2026");

    const cjk = [
      year(),
      lit("年"),
      num(2, 12, "M", false),
      lit("月"),
      num(2, 31, "d", false),
      lit("日 "),
      { ...num(2, 23, "H", false), clamp: true },
      lit(":"),
      num(2, 59, "mm"),
    ];
    expect(typeKeys(cjk, "2026 12 8 15 30")).toBe("2026年12月8日 15:30");
  });
});

describe("deleteBack", () => {
  test("deletes the separators after a part and the part's last character", () => {
    expect(deleteBack(numeric, "12/")).toBe("1");
    expect(deleteBack(numeric, "12/08/2026 ")).toBe("12/08/202");
  });

  test("treats a literal letter like any other separator", () => {
    const iso = [year(), lit("T"), num(2, 23, "HH")];
    expect(deleteBack(iso, "2026T")).toBe("202");
  });

  test("deletes a literal's words along with it", () => {
    expect(deleteBack(spelled, "3 de ")).toBe("");
    expect(deleteBack(spelled, "13 de ")).toBe("1");
  });

  test("leaves text that does not end in a separator to the browser", () => {
    expect(deleteBack(numeric, "1")).toBeNull();
    expect(deleteBack(numeric, "")).toBeNull();
  });
});

describe("matchName", () => {
  test("matches exactly before matching by prefix", () => {
    expect(matchName(["mar", "march"], "mar")).toBe(0);
  });

  test("ignores spaces and dots, like the narrow no-break space in Spanish p. m.", () => {
    const meridiems = ["a. m.", "p. m."];
    for (const typed of ["p. m.", "p. m.", "p.m.", "pm", "p"]) {
      expect(matchName(meridiems, typed)).toBe(1);
    }
  });

  test("finds nothing for an unknown name", () => {
    expect(matchName(months, "xyz")).toBe(-1);
  });
});
