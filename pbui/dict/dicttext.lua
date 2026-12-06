--[[--
A dictionary lookup's result as plain text, for a dictionary note (dictnote.lua) and the
panel's header. Dictionaries come in many formats: what one gets wrong is fixed here, as
it turns up.

- Plain-text definitions (StarDict's `x`, dictd) are kept as they are, trimmed.
- HTML definitions (StarDict's `h`: GCIDE, WikDict) go through KOReader's htmlToPlainText,
  which breaks lines only at <br> and <p>: block elements are made <br>s first, so
  WikDict's translations (an <ol> of <div>s) aren't run into one line. An ordered list's
  items are numbered ("1. "), others bulleted ("• "), as the panel shows them.
]]

local util = require("util")

local DictText = {}

-- Block elements htmlToPlainText would run together
local BLOCKS = {
    "div",
    "li",
    "ol",
    "ul",
    "dl",
    "dt",
    "dd",
    "tr",
    "table",
    "blockquote",
    "h1",
    "h2",
    "h3",
    "h4",
    "h5",
    "h6",
}

--- Text on one line: runs of spaces and line breaks become a space
function DictText.oneLine(text)
    return ((text or ""):gsub("%s+", " "):gsub("^ ", ""):gsub(" $", ""))
end

--- An HTML definition as text, a line for each block
function DictText.html(html)
    -- The source's own line breaks are spaces, as in any HTML
    html = html:gsub("%s*\n%s*", " ")
    html = html:gsub("<%s*[oO][lL]%f[^%w][^>]*>(.-)<%s*/%s*[oO][lL]%s*>", function(list)
        local count = 0
        return "<br>"
            .. list:gsub("<%s*[lL][iI]%f[^%w][^>]*>", function()
                count = count + 1
                return "<br>" .. count .. ". "
            end)
            .. "<br>"
    end)
    html = html:gsub("<%s*[lL][iI]%f[^%w][^>]*>", "<br>• ")
    for _index, tag in ipairs(BLOCKS) do
        for _index, t in ipairs { tag, tag:upper() } do
            html = html:gsub("<%s*/?%s*" .. t .. "%f[^%w][^>]*>", "<br>")
        end
    end
    local text = util.htmlToPlainText(html)
    -- One line break between blocks, however many closed there
    text = text:gsub("[ \t]*\n[%s]*", "\n")
    -- An item's number or bullet with its text, when the item's text is a block of its own
    text = ("\n" .. text):gsub("(\n%d+%.)\n", "%1 "):gsub("(\n•)\n", "%1 ")
    return util.trim(text)
end

--- A lookup result's definition as text ("" without one)
function DictText.definition(result)
    if not result then return "" end
    local text = result.definition or ""
    if result.is_html then return DictText.html(text) end
    return util.trim(text)
end

return DictText
