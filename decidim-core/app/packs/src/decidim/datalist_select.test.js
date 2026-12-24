/* global jest */
import { datalistSelect } from "src/decidim/datalist_select";

describe("datalistSelect", () => {
  let wrapper = null;
  let hiddenInput = null;
  let textInput = null;
  let callback = null;

  const addOption = (text, id) => {
    const option = document.createElement("option");
    option.textContent = text;
    option.dataset.value = id;
    wrapper.querySelector("datalist").appendChild(option);
  };

  const pick = (text) => {
    const option = Array.from(wrapper.querySelectorAll("option")).find((opt) => opt.textContent === text);
    textInput.value = option.value;
    textInput.dispatchEvent(new Event("input"));
  };

  beforeEach(() => {
    document.body.innerHTML = `
      <div id="choose-template">
        <input type="hidden" name="template_id">
        <label for="select-template">Template</label>
        <input type="text" name="select-template" list="template-list" autocomplete="off">
        <datalist id="template-list"></datalist>
      </div>
    `;
    wrapper = document.querySelector("#choose-template");
    hiddenInput = wrapper.querySelector("input[type='hidden']");
    textInput = wrapper.querySelector("input[type='text']");
    callback = jest.fn();

    addOption("Plain name", "1");
    addOption("Test: Use of special characters ?!-&", "2");
    addOption("Inscripció <trobades>", "3");
    addOption(" Leading space", "4");
    addOption("Trailing space ", "5");
    addOption("Double  space", "6");

    datalistSelect(wrapper, callback);
  });

  it("does nothing without a target", () => {
    expect(() => datalistSelect(null, callback)).not.toThrow();
  });

  it("selects an option with a plain name", () => {
    pick("Plain name");

    expect(hiddenInput.value).toBe("1");
    expect(callback).toHaveBeenCalledWith("1");
  });

  it.each([
    ["an ampersand", "Test: Use of special characters ?!-&", "2"],
    ["angle brackets", "Inscripció <trobades>", "3"],
    ["a leading space", " Leading space", "4"],
    ["a trailing space", "Trailing space ", "5"],
    ["a double space", "Double  space", "6"]
  ])("selects an option whose name has %s", (_description, text, id) => {
    pick(text);

    expect(hiddenInput.value).toBe(id);
    expect(callback).toHaveBeenCalledTimes(1);
    expect(callback).toHaveBeenCalledWith(id);
  });

  it("does not select anything when the text does not match an option", () => {
    textInput.value = "Plain";
    textInput.dispatchEvent(new Event("input"));

    expect(hiddenInput.value).toBe("");
    expect(callback).not.toHaveBeenCalled();
  });
});
