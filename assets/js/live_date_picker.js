export default {
  Calendar: {
    registerHighlightDateRange() {
      const dayGrid = document.querySelector(`#${this.el.id}-day-grid`);
      dayGrid.addEventListener("mouseover", (event) => {
        if (
          dayGrid.hasAttribute("data-selecting-end") &&
          event.target instanceof HTMLButtonElement
        ) {
          document
            .querySelectorAll(".first-date,.last-date,.date-in-range")
            .forEach((el) => {
              el.classList.remove("first-date", "last-date", "date-in-range");
            });

          const origin = document.querySelector(
            `#${this.el.id}-day-grid [data-selected]`
          );
          const elBefore = event.target.hasAttribute("data-before");

          event.target.classList.add(elBefore ? "first-date" : "last-date");

          for (
            let hlEl = event.target;
            hlEl !== null && !hlEl.isSameNode(origin);
            hlEl = elBefore
              ? hlEl.nextElementSibling
              : hlEl.previousElementSibling
          ) {
            hlEl.classList.add("date-in-range");
          }

          origin?.classList.add(
            "date-in-range",
            elBefore ? "last-date" : "first-date"
          );
        }
      });
    },
    mounted() {
      this.handleEvent("notify_changed", (event) => {
        if (this.el.id === event.id) {
          this.el
            .querySelector(event.field)
            .dispatchEvent(new Event("input", { bubbles: true }));
        }
      });

      this.registerHighlightDateRange();

      /*
       * @type {NodeList}
       */
      const timeInputs = this.el.querySelectorAll(
        `#${this.el.id}-time-select input, #${this.el.id}-time-select button`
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
                if (
                  isNaN(event.key) &&
                  !["Backspace", "Tab"].includes(event.key)
                )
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
