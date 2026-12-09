import createDynamicFields from "src/decidim/admin/dynamic_fields.component"

const options = {
  placeholderId: "ID",
  wrapperSelector: ".dyn-wrapper",
  containerSelector: ".dyn-list",
  fieldSelector: ".dyn-field",
  addFieldButtonSelector: ".add",
  fieldTemplateSelector: ".dyn-template",
  removeFieldButtonSelector: ".rm"
};

const templateTags = [
  ["<template>", "<template", "</template>"],
  ["<script type=\"text/template\">", "<script type=\"text/template\"", "</script>"]
];

describe("DynamicFieldsComponent", () => {
  afterEach(() => {
    document.body.innerHTML = "";
  });

  describe.each(templateTags)("with %s templates", (_name, open, close) => {
    it("adds a field and interpolates the placeholder", () => {
      document.body.innerHTML = `
        <div class="dyn-wrapper">
          <div class="dyn-list"></div>
          <button class="add">Add</button>
          ${open} class="dyn-template decidim-template">
            <div class="dyn-field"><input name="foo[ID][bar]" id="foo_ID_bar"></div>
          ${close}
        </div>
      `;

      createDynamicFields(options);
      document.querySelector(".add").click();

      const inputs = document.querySelectorAll(".dyn-list .dyn-field input");
      expect(inputs).toHaveLength(1);
      expect(inputs[0].name).toMatch(/^foo\[\d+\]\[bar\]$/);
      expect(inputs[0].id).toMatch(/^foo_\d+_bar$/);
    });

    it("picks the template with the requested class among several ones", () => {
      document.body.innerHTML = `
        <div class="dyn-wrapper">
          <div class="dyn-list"></div>
          ${open} class="tpl-a decidim-template">
            <div class="dyn-field" data-marker="A"></div>
          ${close}
          ${open} class="tpl-b decidim-template">
            <div class="dyn-field" data-marker="B"></div>
          ${close}
        </div>
      `;

      createDynamicFields(options)._addField(".tpl-b");

      const fields = document.querySelectorAll(".dyn-list .dyn-field");
      expect(fields).toHaveLength(1);
      expect(fields[0].dataset.marker).toEqual("B");
    });

    it("duplicates and interpolates the sub-template mapped through `data-template`", () => {
      document.body.innerHTML = `
        <div class="dyn-wrapper">
          <div class="dyn-list"></div>
          ${open} class="dyn-template decidim-template">
            <div class="dyn-field"><div class="sub-list" data-template="#sub"></div></div>
          ${close}
          ${open} class="decidim-template" id="sub">
            <div class="sub-field"><style></style><input name="foo[ID][sub][]"></div>
          ${close}
        </div>
      `;

      createDynamicFields(options)._addField(".dyn-template");

      const selector = document.querySelector(".dyn-list .sub-list").dataset.template;
      expect(selector).toMatch(/^#sub-\d+$/);
      expect(document.querySelector(selector).innerHTML).toMatch(/name="foo\[\d+\]\[sub\]\[\]"/);
    });

    it("moves the templates to the bottom of the list", () => {
      document.body.innerHTML = `
        <div class="dyn-wrapper">
          <div class="dyn-list">
            <div class="dyn-field"></div>
            ${open} class="dyn-template decidim-template">
              <div class="dyn-field"></div>
            ${close}
            <div class="dyn-field"></div>
          </div>
        </div>
      `;

      createDynamicFields(options);

      const children = Array.from(document.querySelector(".dyn-list").children);
      expect(children.map((child) => child.classList.contains("dyn-field"))).toEqual([true, true, false]);
    });

    it("leaves the template of a nested wrapper inside its field", () => {
      document.body.innerHTML = `
        <div class="dyn-wrapper">
          <div class="dyn-list">
            <div class="dyn-field">
              <div class="sub-wrapper">
                <div class="sub-list"></div>
                <button class="sub-add">Add</button>
                ${open} class="decidim-template">
                  <div class="sub-field"><input name="foo[1][sub][SUB]"></div>
                ${close}
              </div>
            </div>
          </div>
        </div>
      `;

      createDynamicFields(options);
      createDynamicFields({
        placeholderId: "SUB",
        wrapperSelector: ".sub-wrapper",
        containerSelector: ".sub-list",
        fieldSelector: ".sub-field",
        addFieldButtonSelector: ".sub-add",
        removeFieldButtonSelector: ".sub-rm"
      });
      document.querySelector(".sub-add").click();

      const inputs = document.querySelectorAll(".sub-list .sub-field input");
      expect(inputs).toHaveLength(1);
      expect(inputs[0].name).toMatch(/^foo\[1\]\[sub\]\[\d+\]$/);
    });
  });

  it("adds a field from a `<template>` without the class", () => {
    document.body.innerHTML = `
      <div class="dyn-wrapper">
        <div class="dyn-list"></div>
        <template><div class="dyn-field"></div></template>
      </div>
    `;

    createDynamicFields(options)._addField();

    expect(document.querySelectorAll(".dyn-list .dyn-field")).toHaveLength(1);
  });

  it("interpolates a `<template>` sub-template of a `<script type=\"text/template\">` field", () => {
    document.body.innerHTML = `
      <div class="dyn-wrapper">
        <div class="dyn-list"></div>
        <script type="text/template" class="dyn-template decidim-template">
          <div class="dyn-field"><div class="sub-list" data-template="#sub"></div></div>
        </script>
        <template class="decidim-template" id="sub">
          <div class="sub-field"><input name="foo[ID][sub][]"></div>
        </template>
      </div>
    `;

    createDynamicFields(options)._addField(".dyn-template");

    const subtemplate = document.querySelector(document.querySelector(".dyn-list .sub-list").dataset.template);
    expect(subtemplate.content.querySelector("input").name).toMatch(/^foo\[\d+\]\[sub\]\[\]$/);
  });
});
