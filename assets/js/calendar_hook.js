import { deleteBack, maskText } from "./date_mask";

// The day grid's `data-editing` and `data-anchor-offscreen` values, and the
// inputs' `data-bound`, as the server renders them.
const EDITING_START = "start";
const ANCHOR_BEFORE = "before";
const ANCHOR_AFTER = "after";
const BOUND_START = "start";
const BOUND_END = "end";

// The `KeyboardEvent.key` values typing into the inputs handles.
const KEYS = { BACKSPACE: "Backspace", ENTER: "Enter", ESCAPE: "Escape" };

/**
 * Which day cells a hover previews, by index into the grid.
 *
 * The anchor is the bound not being edited. An anchor in another month sits
 * just off the grid: index -1 before it, `cellCount` after it. A start
 * hovered after the end previews alone, since picking it opens the end; a lone
 * selected day stays shown beside it, a range would clutter.
 *
 * @returns {{first: number, last: number, keepSelection: boolean}}
 */
export const previewCells = ({
  targetIndex,
  anchorIndex,
  editing,
  selectedCount,
}) => {
  if (editing === EDITING_START && targetIndex > anchorIndex) {
    return {
      first: targetIndex,
      last: targetIndex,
      keepSelection: selectedCount <= 1,
    };
  }

  return {
    first: Math.min(targetIndex, anchorIndex),
    last: Math.max(targetIndex, anchorIndex),
    keepSelection: false,
  };
};

export const CalendarHook = {
  // Paints `previewCells` while the user hovers a day. The server's own
  // selection classes are saved and put back when the pointer leaves.
  registerHighlightDateRange() {
    const dayGrid = document.querySelector(`#${this.el.id}-day-grid`);
    if (dayGrid === null) return;

    let serverClasses = [];
    const restore = () => {
      // A LiveView patch drops `data-previewing` along with the painted classes.
      if (!dayGrid.hasAttribute("data-previewing")) return;
      serverClasses.forEach(([el, className]) => (el.className = className));
      dayGrid.removeAttribute("data-previewing");
    };

    dayGrid.addEventListener("mouseover", (event) => {
      const target = event.target;
      if (!(target instanceof HTMLButtonElement)) return;
      if (target.disabled) return restore();

      const cells = [...dayGrid.children];
      const offscreen = dayGrid.dataset.anchorOffscreen;
      const anchorIndex =
        offscreen === ANCHOR_BEFORE
          ? -1
          : offscreen === ANCHOR_AFTER
            ? cells.length
            : cells.findIndex((el) => el.hasAttribute("data-anchor"));
      if (anchorIndex === -1 && offscreen !== ANCHOR_BEFORE) return;

      restore();
      serverClasses = cells.map((el) => [el, el.className]);
      dayGrid.setAttribute("data-previewing", "");

      const { first, last, keepSelection } = previewCells({
        targetIndex: cells.indexOf(target),
        anchorIndex,
        editing: dayGrid.dataset.editing,
        selectedCount: cells.filter((el) =>
          el.classList.contains("date-in-range")
        ).length,
      });

      if (!keepSelection) {
        cells.forEach((el) =>
          el.classList.remove("first-date", "last-date", "date-in-range")
        );
      }

      cells[first]?.classList.add("first-date");
      cells[last]?.classList.add("last-date");
      cells
        .slice(Math.max(first, 0), last + 1)
        .forEach((el) =>
          el.classList.add(
            "date-in-range",
            ...(cells.indexOf(el) === anchorIndex ? [] : ["date-preview"])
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

      // Lays the typed text out invisibly so the preview of what is left
      // lines up right after it. Text the mask did not shape gets no preview.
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

      // `onAccepted` runs once the server has taken the text, at once for
      // text it took before. Text already on its way keeps the callback for
      // its reply, so Enter straight after the last keystroke still lands.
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

      // A finished start hands typing on to the end, unless the user has
      // already moved elsewhere.
      const moveToEnd = () => {
        if (bound !== BOUND_START || document.activeElement !== input) return;
        this.el.querySelector(`input[data-bound="${BOUND_END}"]`)?.focus();
      };

      input.addEventListener("focus", () => {
        input.value = input.dataset.editValue ?? "";
        lastPushed = input.value;
        // Invalid text kept from before is shown again to fix, not taken.
        accepted = input.dataset.revertValue || null;
        input.select();
        showRest();
      });

      input.addEventListener("input", (event) => {
        event.stopPropagation();
        const typingAtEnd =
          event.inputType?.startsWith("insert") &&
          input.selectionStart === input.value.length;
        const masked = maskText(spec(), input.value);
        if (typingAtEnd) input.value = masked.text;
        if (masked.complete) {
          pushText(input.value, typingAtEnd ? moveToEnd : undefined);
        }
        showRest();
      });

      input.addEventListener("change", (event) => event.stopPropagation());

      input.addEventListener("keydown", (event) => {
        const caretAtEnd =
          input.selectionStart === input.value.length &&
          input.selectionEnd === input.value.length;
        const shorter =
          event.key === KEYS.BACKSPACE && caretAtEnd
            ? deleteBack(spec(), input.value)
            : null;

        if (shorter !== null) {
          event.preventDefault();
          input.value = shorter;
          showRest();
        } else if (event.key === KEYS.ENTER) {
          event.preventDefault();
          commit(moveToEnd);
        } else if (
          event.key === KEYS.ESCAPE &&
          input.value === "" &&
          !input.dataset.revertValue
        ) {
          this.el
            .querySelector(`[id="${this.el.id}-calendar-select"]`)
            ?.dispatchEvent(new Event("hide"));
        } else if (event.key === KEYS.ESCAPE) {
          input.value = input.dataset.revertValue ?? "";
          lastPushed = input.value;
          this.pushEventTo(this.el, "cancel_typing", { bound });
          showRest();
        }
      });

      // The server has the last word on what was typed, short years included.
      // Text it cannot read stays in the input with its error, for the user to
      // fix or Escape.
      input.addEventListener("blur", () => {
        commit();
        input.value = input.dataset.displayValue ?? "";
      });
    });
  },

  mounted() {
    // Tabbing away closes the dropdowns, as clicking away does. Focus lost to
    // nothing (a click on the calendar's padding) is left to the clickaway.
    this.el.addEventListener("focusout", (event) => {
      if (event.relatedTarget && !this.el.contains(event.relatedTarget)) {
        this.el
          .querySelectorAll('[phx-hook="FloatingUI"]')
          .forEach((dropdown) => dropdown.dispatchEvent(new Event("hide")));
      }
    });

    this.el.addEventListener("input", (event) => {
      if (event.target.name === this.el.dataset.timezoneName) {
        this.pushEventTo(this.el, "change_timezone", {
          timezone: event.target.value,
        });
      }
    });

    this.registerTyping();

    this.handleEvent("notify_changed", (event) => {
      if (this.el.id === event.id) {
        this.el
          .querySelector(event.field)
          .dispatchEvent(new Event("input", { bubbles: true }));
      }
    });

    this.handleEvent("ping_today", (event) => {
      if (this.el.id !== event.id) return;
      const reduceMotion = matchMedia(
        "(prefers-reduced-motion: reduce)"
      ).matches;
      this.el.querySelector("[data-today-ping]")?.animate(
        reduceMotion
          ? [{ opacity: 1 }, { opacity: 0 }]
          : [
              { opacity: 1, transform: "scale(0.6)" },
              { opacity: 0, transform: "scale(1.5)" },
            ],
        { duration: 900, easing: "ease-out" }
      );
    });

    // Scrolls each list in the month and year panel to its current entry when
    // the panel opens, without scrolling the page the way scrollIntoView would.
    // JS.toggle shows the panel on a later frame, so measure once it is laid out.
    const scrollToCurrent = (panel) =>
      requestAnimationFrame(() =>
        panel.querySelectorAll("[data-scroll-to-current]").forEach((list) => {
          const current = list.querySelector("[aria-current]");
          if (current === null) return;
          list.scrollTop =
            current.offsetTop -
            list.offsetTop -
            (list.clientHeight - current.offsetHeight) / 2;
        })
      );

    this.el.addEventListener("calendar:scroll-to-current", (event) =>
      scrollToCurrent(event.target)
    );

    // Sent after a month or year pick, once the patch has moved the highlight.
    this.handleEvent("scroll_to_current", (event) => {
      if (this.el.id !== event.id) return;
      scrollToCurrent(this.el.querySelector(`#${this.el.id}-month-year-panel`));
    });

    this.registerHighlightDateRange();

    /*j
     * @type {NodeList}
     */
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
            field: input.dataset.field,
          });
        }
      );
    });
  },
};

const focusInput = (inputs, index, direction = 1) => {
  let inputIndex = index + direction;
  if (inputIndex < 0) {
    inputIndex = 0;
  } else if (inputIndex >= inputs.length) {
    inputIndex = inputs.length - 1;
  }
  const nextInput = inputs.item(inputIndex);
  nextInput.focus();
};

const handleUpDownArrowKey = (hook, event, delta) => {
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
