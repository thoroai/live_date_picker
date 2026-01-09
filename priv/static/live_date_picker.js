var ExFloatingUI = (() => {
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
  var live_date_picker_default = {
    Calendar: {
      mounted() {
        this.handleEvent("notify_changed", (event) => {
          if (this.el.id === event.id) {
            this.el.querySelector(event.field).dispatchEvent(new Event("input", { bubbles: true }));
          }
        });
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
  return __toCommonJS(live_date_picker_exports);
})();
