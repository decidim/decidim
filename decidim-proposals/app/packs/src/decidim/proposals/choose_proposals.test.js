/* global global, jest */
/**
 * @jest-environment jsdom
 */

import "src/decidim/proposals/choose_proposals"

describe("Proposal picker", () => {
  const originalFetch = global.fetch
  let picker = null

  beforeEach(() => {
    global.fetch = jest.fn()
    document.body.innerHTML = `
      <select id="proposals_list" multiple data-tm-items="[1]" data-tm-name="close_meeting[proposal_ids]" data-tm-url="/proposals_picker">
        <option value="1">#1 - Existing proposal</option>
      </select>`
    document.dispatchEvent(new Event("turbo:load"))
    picker = document.querySelector("#proposals_list").tomselect
  })

  afterEach(() => {
    picker.destroy()
    document.body.innerHTML = ""
    global.fetch = originalFetch
  })

  const search = (query) => {
    picker.control_input.value = query
    picker.control_input.dispatchEvent(new Event("input"))
  }

  it("ignores stale responses when the query changes", async () => {
    let reply = null
    const started = new Promise((resolve) => {
      global.fetch.mockImplementationOnce(() => new Promise((finish) => {
        reply = finish
        resolve()
      }))
    })
    search("Old")
    await started

    global.fetch.mockResolvedValue({ ok: true, json: () => [{ value: 3, text: "New" }] })
    const current = new Promise((resolve) => picker.on("load", resolve))
    search("New")
    await current

    const stale = new Promise((resolve) => picker.on("load", resolve))
    reply({ ok: true, json: () => [{ value: 2, text: "Old" }] })
    await stale
    expect(picker.options["2"]).toBeUndefined()
    expect(picker.options["3"].text).toBe("New")
  })

  it("loads and submits a remote option alongside an existing selection", async () => {
    const result = { value: 1001, text: "#1001 - Seeds & <b>tools</b>" }
    global.fetch.mockResolvedValue({ ok: true, json: () => [result] })
    const loaded = new Promise((resolve) => picker.on("load", resolve))
    search("#1001")
    await loaded

    expect(new URL(global.fetch.mock.calls[0][0]).searchParams.get("q")).toBe("#1001")
    picker.addItem("1001")
    const inputs = document.querySelectorAll("input[name='close_meeting[proposal_ids][]']")
    expect(Array.from(inputs, (input) => input.value)).toEqual(["1", "1001"])
    expect(picker.control.textContent).toContain(result.text)
    expect(picker.control.querySelector("b")).toBeNull()
  })
})
