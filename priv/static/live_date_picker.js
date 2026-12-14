var LiveDatePicker = (() => {
  var __defProp = Object.defineProperty;
  var __getOwnPropDesc = Object.getOwnPropertyDescriptor;
  var __getOwnPropNames = Object.getOwnPropertyNames;
  var __hasOwnProp = Object.prototype.hasOwnProperty;
  var __export = (target, all) => {
    for (var name in all)
      __defProp(target, name, { get: all[name], enumerable: true });
  };
  var __copyProps = (to, from, except, desc) => {
    if (from && typeof from === "object" || typeof from === "function") {
      for (let key of __getOwnPropNames(from))
        if (!__hasOwnProp.call(to, key) && key !== except)
          __defProp(to, key, { get: () => from[key], enumerable: !(desc = __getOwnPropDesc(from, key)) || desc.enumerable });
    }
    return to;
  };
  var __toCommonJS = (mod) => __copyProps(__defProp({}, "__esModule", { value: true }), mod);

  // js/live_date_picker.js
  var live_date_picker_exports = {};
  __export(live_date_picker_exports, {
    default: () => live_date_picker_default
  });

  // js/date_mask.js
  var normalize = (text) => text.normalize("NFD").replace(/[\p{M}\s.]/gu, "").toLowerCase();
  var words = (text) => text.match(/\p{L}[\p{L}\p{M}.]*/gu) ?? [];
  var matchName = (options, typed) => {
    const wanted = normalize(typed);
    const names = options.map(normalize);
    const only = (test) => {
      const hits = names.flatMap((name, i) => test(name) ? [i] : []);
      return hits.length === 1 ? hits[0] : -1;
    };
    const exact = names.indexOf(wanted);
    if (exact !== -1) return exact;
    const begun = only((name) => name.startsWith(wanted));
    if (begun !== -1) return begun;
    return only((name) => wanted.startsWith(name));
  };
  var nearYear = (shortYear, thisYear) => {
    const year = Math.floor(thisYear / 100) * 100 + shortYear;
    return year > thisYear + 20 ? year - 100 : year;
  };
  var takePart = (part, piece, moreTyped, lastField) => {
    const digits = /^\d+/.exec(piece)?.[0];
    if (part.t === "num" || part.t === "name" && part.number && digits) {
      if (digits === void 0) return null;
      const len = part.t === "num" ? part.len : 2;
      const max = part.t === "num" ? part.max : part.options.length;
      const limit = part.pm ? 23 : max;
      const typed = digits.slice(0, len);
      const rest = piece.slice(typed.length);
      const done = typed.length === len || rest !== "" || moreTyped || +typed * 10 > limit;
      if (!done) return { text: typed, done, rest };
      const value = part.clamp && +typed > limit ? String(limit) : typed;
      if (part.t === "name") {
        const name = part.options[+value - 1];
        return name ? { text: name, done, rest } : null;
      }
      if (part.century && value.length <= 2) {
        return { text: String(nearYear(+value, part.century)), done, rest };
      }
      const pad = (v) => part.pad ? v.padStart(len, "0") : v;
      const pmText = part.pm && +value > max ? pad(String(+value - 12)) : void 0;
      return { text: pad(value), done, rest, pmText };
    }
    if (digits !== void 0) return null;
    const index = matchName(part.options, piece);
    return index === -1 || !(moreTyped || lastField) ? { text: piece, done: false, rest: "" } : { text: part.options[index], done: true, rest: "" };
  };
  var maskText = (spec, text) => {
    const pieces = [...text.matchAll(/\d+|\p{L}[\p{L}\p{M}.]*/gu)].map(
      (match) => ({ v: match[0], at: match.index })
    );
    const endsWithSeparator = pieces.length > 0 && !text.endsWith(pieces.at(-1).v);
    let out = "";
    let pendingLiteral = "";
    let afternoon = null;
    const finish = (index) => {
      let next = index + 1;
      while (next < spec.length && spec[next].t === "lit") {
        out += spec[next].v;
        next += 1;
      }
      return next === spec.length ? { text: out, complete: true, rest: "" } : { text: out, complete: false, rest: restHint(spec, next, "") };
    };
    for (const [index, part] of spec.entries()) {
      if (part.t === "lit") {
        pendingLiteral += part.v;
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
      if (pieces.length === 0) {
        const keep = out === "" ? "" : pendingLiteral;
        return {
          text: out + keep,
          complete: false,
          rest: pendingLiteral.slice(keep.length) + restHint(spec, index, "")
        };
      }
      const lastField = !spec.slice(index + 1).some((p) => p.t !== "lit");
      const taken = takePart(
        part,
        pieces[0].v,
        pieces.length > 1 || endsWithSeparator,
        lastField
      );
      if (taken === null) return maskText(spec, text.slice(0, pieces[0].at));
      out += pendingLiteral + taken.text;
      pendingLiteral = "";
      if (taken.pmText) {
        const { text: text2, pmText } = taken;
        afternoon = { at: out.length - text2.length, length: text2.length, pmText };
      }
      if (!taken.done) {
        return {
          text: out,
          complete: false,
          rest: restHint(spec, index, taken.text)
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
  var restHint = (spec, index, typed) => {
    const [current, ...after] = spec.slice(index);
    const currentRest = typed === "" ? current.label : current.t === "num" ? current.label.slice(typed.length) : "";
    return currentRest + after.map((p) => p.t === "lit" ? p.v : p.label).join("");
  };
  var deleteBack = (spec, text) => {
    for (const [index, part] of spec.entries()) {
      let run = "";
      for (let next = index + 1; spec[next]?.t === "lit"; next += 1) {
        run += spec[next].v;
      }
      const before = text.slice(0, text.length - run.length);
      if (part.t !== "lit" && /\p{L}/u.test(run) && before !== "" && text.endsWith(run)) {
        return before.slice(0, -1);
      }
    }
    let end = text.length;
    while (end > 0 && maskText(spec, text.slice(0, end - 1)).text === text) {
      end -= 1;
    }
    return end === text.length ? null : text.slice(0, end - 1);
  };

  // js/calendar_hook.js
  var EDITING_START = "start";
  var ANCHOR_BEFORE = "before";
  var ANCHOR_AFTER = "after";
  var BOUND_START = "start";
  var BOUND_END = "end";
  var KEYS = { BACKSPACE: "Backspace", ENTER: "Enter", ESCAPE: "Escape" };
  var previewCells = ({
    targetIndex,
    anchorIndex,
    editing,
    selectedCount
  }) => {
    if (editing === EDITING_START && targetIndex > anchorIndex) {
      return {
        first: targetIndex,
        last: targetIndex,
        keepSelection: selectedCount <= 1
      };
    }
    return {
      first: Math.min(targetIndex, anchorIndex),
      last: Math.max(targetIndex, anchorIndex),
      keepSelection: false
    };
  };
  var CalendarHook = {
    // Paints `previewCells` while the user hovers a day. The server's own
    // selection classes are saved and put back when the pointer leaves.
    registerHighlightDateRange() {
      const dayGrid = document.querySelector(`#${this.el.id}-day-grid`);
      if (dayGrid === null) return;
      let serverClasses = [];
      const restore = () => {
        if (!dayGrid.hasAttribute("data-previewing")) return;
        serverClasses.forEach(([el, className]) => el.className = className);
        dayGrid.removeAttribute("data-previewing");
      };
      dayGrid.addEventListener("mouseover", (event) => {
        const target = event.target;
        if (!(target instanceof HTMLButtonElement)) return;
        if (target.disabled) return restore();
        const cells = [...dayGrid.children];
        const offscreen = dayGrid.dataset.anchorOffscreen;
        const anchorIndex = offscreen === ANCHOR_BEFORE ? -1 : offscreen === ANCHOR_AFTER ? cells.length : cells.findIndex((el) => el.hasAttribute("data-anchor"));
        if (anchorIndex === -1 && offscreen !== ANCHOR_BEFORE) return;
        restore();
        serverClasses = cells.map((el) => [el, el.className]);
        dayGrid.setAttribute("data-previewing", "");
        const { first, last, keepSelection } = previewCells({
          targetIndex: cells.indexOf(target),
          anchorIndex,
          editing: dayGrid.dataset.editing,
          selectedCount: cells.filter(
            (el) => el.classList.contains("date-in-range")
          ).length
        });
        if (!keepSelection) {
          cells.forEach(
            (el) => el.classList.remove("first-date", "last-date", "date-in-range")
          );
        }
        cells[first]?.classList.add("first-date");
        cells[last]?.classList.add("last-date");
        cells.slice(Math.max(first, 0), last + 1).forEach(
          (el) => el.classList.add(
            "date-in-range",
            ...cells.indexOf(el) === anchorIndex ? [] : ["date-preview"]
          )
        );
      });
      dayGrid.addEventListener("mouseleave", restore);
    },
    // Lets the user type into the date inputs. Focus swaps the shown text for
    // the editing pattern's; typing is masked by `maskText`, and a complete value
    // goes to the server, which parses it in the same pattern. Blur puts the
    // shown text back. The inputs have no name, so their keystrokes are kept
    // from the caller's form.
    registerTyping() {
      this.el.querySelectorAll("input[data-mask]").forEach((input) => {
        const bound = input.dataset.bound;
        const spec = () => JSON.parse(input.dataset.mask);
        const ghost = input.parentElement.querySelector("[data-ghost]");
        let lastPushed = null;
        const showRest = () => {
          const { text, rest } = maskText(spec(), input.value);
          const typed = document.createElement("span");
          typed.className = "invisible";
          typed.textContent = input.value;
          if (text === input.value && rest !== "") {
            ghost?.replaceChildren(typed, rest);
          } else {
            ghost?.replaceChildren();
          }
        };
        let accepted = null;
        let pendingAccepted;
        const pushText = (text, onAccepted) => {
          if (text === accepted) return onAccepted?.();
          if (text === lastPushed) {
            pendingAccepted = onAccepted ?? pendingAccepted;
            return;
          }
          lastPushed = text;
          pendingAccepted = onAccepted;
          this.pushEventTo(this.el, "type_date", { bound, text }, (reply) => {
            if (!reply.valid) return;
            accepted = text;
            if (text === lastPushed) pendingAccepted?.();
          });
        };
        const commit = (onAccepted) => {
          const text = input.value.trim();
          if (text === "") {
            if (input.dataset.editValue) {
              this.pushEventTo(this.el, "clear_bound", { bound });
            }
          } else {
            pushText(text, onAccepted);
          }
        };
        const moveToEnd = () => {
          if (bound !== BOUND_START || document.activeElement !== input) return;
          this.el.querySelector(`input[data-bound="${BOUND_END}"]`)?.focus();
        };
        input.addEventListener("focus", () => {
          input.value = input.dataset.editValue ?? "";
          lastPushed = input.value;
          accepted = input.dataset.revertValue || null;
          input.select();
          showRest();
        });
        input.addEventListener("input", (event) => {
          event.stopPropagation();
          const typingAtEnd = event.inputType?.startsWith("insert") && input.selectionStart === input.value.length;
          const masked = maskText(spec(), input.value);
          if (typingAtEnd) input.value = masked.text;
          if (masked.complete) {
            pushText(input.value, typingAtEnd ? moveToEnd : void 0);
          }
          showRest();
        });
        input.addEventListener("change", (event) => event.stopPropagation());
        input.addEventListener("keydown", (event) => {
          const caretAtEnd = input.selectionStart === input.value.length && input.selectionEnd === input.value.length;
          const shorter = event.key === KEYS.BACKSPACE && caretAtEnd ? deleteBack(spec(), input.value) : null;
          if (shorter !== null) {
            event.preventDefault();
            input.value = shorter;
            showRest();
          } else if (event.key === KEYS.ENTER) {
            event.preventDefault();
            commit(moveToEnd);
          } else if (event.key === KEYS.ESCAPE && input.value === "" && !input.dataset.revertValue) {
            this.el.querySelector(`[id="${this.el.id}-calendar-select"]`)?.dispatchEvent(new Event("hide"));
          } else if (event.key === KEYS.ESCAPE) {
            input.value = input.dataset.revertValue ?? "";
            lastPushed = input.value;
            this.pushEventTo(this.el, "cancel_typing", { bound });
            showRest();
          }
        });
        input.addEventListener("blur", () => {
          commit();
          input.value = input.dataset.displayValue ?? "";
        });
      });
    },
    mounted() {
      this.el.addEventListener("focusout", (event) => {
        if (event.relatedTarget && !this.el.contains(event.relatedTarget)) {
          this.el.querySelectorAll('[phx-hook="FloatingUI"]').forEach((dropdown) => dropdown.dispatchEvent(new Event("hide")));
        }
      });
      this.el.addEventListener("input", (event) => {
        if (event.target.name === this.el.dataset.timezoneName) {
          this.pushEventTo(this.el, "change_timezone", {
            timezone: event.target.value
          });
        }
      });
      this.registerTyping();
      this.handleEvent("notify_changed", (event) => {
        if (this.el.id === event.id) {
          this.el.querySelector(event.field).dispatchEvent(new Event("input", { bubbles: true }));
        }
      });
      this.handleEvent("ping_today", (event) => {
        if (this.el.id !== event.id) return;
        const reduceMotion = matchMedia(
          "(prefers-reduced-motion: reduce)"
        ).matches;
        this.el.querySelector("[data-today-ping]")?.animate(
          reduceMotion ? [{ opacity: 1 }, { opacity: 0 }] : [
            { opacity: 1, transform: "scale(0.6)" },
            { opacity: 0, transform: "scale(1.5)" }
          ],
          { duration: 900, easing: "ease-out" }
        );
      });
      const scrollToCurrent = (panel) => requestAnimationFrame(
        () => panel.querySelectorAll("[data-scroll-to-current]").forEach((list) => {
          const current = list.querySelector("[aria-current]");
          if (current === null) return;
          list.scrollTop = current.offsetTop - list.offsetTop - (list.clientHeight - current.offsetHeight) / 2;
        })
      );
      this.el.addEventListener(
        "calendar:scroll-to-current",
        (event) => scrollToCurrent(event.target)
      );
      this.handleEvent("scroll_to_current", (event) => {
        if (this.el.id !== event.id) return;
        scrollToCurrent(this.el.querySelector(`#${this.el.id}-month-year-panel`));
      });
      this.registerHighlightDateRange();
      const timeInputs = this.el.querySelectorAll(
        `#${this.el.id}-time-select :is([data-unit], [phx-value-unit])`
      );
      timeInputs.forEach((input, index) => {
        const isButton = input.tagName === "BUTTON";
        input.addEventListener(
          "keydown",
          /** @param {KeyboardEvent} */
          (event) => {
            let nextInput = 1;
            let delta = 1;
            switch (event.key) {
              case "ArrowDown":
                delta = -1;
              case "ArrowUp":
                if (isButton) return;
                event.preventDefault();
                handleUpDownArrowKey(this, event, delta);
                break;
              case "ArrowLeft":
                nextInput = -1;
              case "ArrowRight":
                event.preventDefault();
                focusInput(timeInputs, index, nextInput);
                break;
              case "Enter":
                if (isButton) return;
                event.preventDefault();
                focusInput(timeInputs, index, nextInput);
                break;
              default:
                if (isNaN(event.key) && !["Backspace", "Tab"].includes(event.key))
                  event.preventDefault();
                break;
            }
          }
        );
        if (isButton) return;
        input.addEventListener("focus", () => input.select());
        input.addEventListener(
          "input",
          /** @param {InputEvent} */
          (event) => {
            event.stopPropagation();
            const inputValue = event.target.value;
            if (inputValue.length === 2) {
              const maxValue = Number(event.target.dataset.max);
              const numericValue = Number(inputValue);
              const finalValue = Math.min(numericValue, maxValue);
              event.target.value = String.prototype.padStart.call(
                finalValue,
                2,
                "0"
              );
              focusInput(timeInputs, index);
            }
          }
        );
        input.addEventListener(
          "change",
          /** @param {ChangeEvent} */
          (event) => {
            event.stopPropagation();
            this.pushEventTo(this.el, "select_time", {
              value: event.target.value,
              unit: input.dataset.unit,
              field: input.dataset.field
            });
          }
        );
      });
    }
  };
  var focusInput = (inputs, index, direction = 1) => {
    let inputIndex = index + direction;
    if (inputIndex < 0) {
      inputIndex = 0;
    } else if (inputIndex >= inputs.length) {
      inputIndex = inputs.length - 1;
    }
    const nextInput = inputs.item(inputIndex);
    nextInput.focus();
  };
  var handleUpDownArrowKey = (hook, event, delta) => {
    const maxValue = Number(event.target.dataset.max);
    const minValue = Number(event.target.dataset.min);
    const target = event.target;
    const inputValue = Number(target.value);
    console.log(maxValue, minValue);
    if (event.shiftKey) {
      const modFive = inputValue % 5;
      delta = delta > 0 ? 5 - modFive : modFive === 0 ? -5 : -modFive;
    }
    let nextValue = inputValue + delta;
    if (nextValue < minValue) {
      nextValue = maxValue;
    } else if (nextValue > maxValue) {
      nextValue = minValue;
    }
    target.value = String.prototype.padStart.call(nextValue, 2, "0");
    target.select();
    hook.liveSocket.debounce(target, "blur", "change", () => {
      target.dispatchEvent(new Event("change"));
    });
  };

  // js/live_date_picker.js
  var live_date_picker_default = { Calendar: CalendarHook };
  return __toCommonJS(live_date_picker_exports);
})();
