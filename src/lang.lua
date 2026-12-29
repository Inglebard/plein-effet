-- Plein Effet: translations.
--
-- Each language is one text file at the root of the game: lang-en.txt, lang-fr.txt...
-- Files are read from the game itself, then from the folder that holds pleineffet.love.
-- So a translation can be added or corrected without rebuilding the game.
-- A text missing from a language falls back to English.
local utf8 = require "utf8"
local Lang = {list = {}, code = "en"} -- list: language codes, sorted
local files = {}                      -- code -> {key = text}
local text = {}                       -- texts of the current language
local folder                          -- folder that holds pleineffet.love, if any

local PATTERN = "^lang%-([%w_-]+)%.txt$"

-- "key = text" lines; empty lines and lines starting with # are ignored.
local function add(code, content)
  local t = files[code] or {}
  for line in (content:gsub("^\239\187\191", "").."\n"):gmatch("(.-)\r?\n") do
    local key, value = line:match("^%s*([%w_]+)%s*=%s*(.-)%s*$")
    if key and value ~= "" then
      -- LÖVE stops on invalid UTF-8: skip the text rather than crash.
      if utf8.len(value) then t[key] = value
      else print("lang-"..code..".txt: '"..key.."' is not valid UTF-8, ignored") end
    end
  end
  files[code] = t
end

local function readOutside(name)
  local f = folder and io.open(folder.."/"..name, "rb")
  if not f then return end
  local content = f:read("*a")
  f:close()
  return content
end

function Lang.load()
  for _, name in ipairs(love.filesystem.getDirectoryItems("")) do
    local code = name:match(PATTERN)
    if code then add(code, love.filesystem.read(name)) end
  end
  -- LÖVE cannot list a folder outside of the game, hence the call to ls.
  if love.filesystem.getSource():match("%.love$") and love.system.getOS() ~= "Windows" then
    folder = love.filesystem.getSourceBaseDirectory()
    local ok, pipe = pcall(io.popen, "ls -1 '"..folder:gsub("'", "'\\''").."' 2>/dev/null")
    if ok and pipe then
      for name in pipe:lines() do
        local code = name:match(PATTERN)
        local content = code and readOutside(name)
        if content then add(code, content) end
      end
      pipe:close()
    end
  end
  for code in pairs(files) do Lang.list[#Lang.list+1] = code end
  table.sort(Lang.list)
end

-- Selects a language; an unknown code selects English.
function Lang.use(code)
  Lang.code = files[code] and code or "en"
  text = setmetatable({}, {__index = function(_, key) return files[Lang.code][key] or files.en[key] or key end})
end

-- Selects the language of the system if there is a translation, otherwise English.
function Lang.system()
  local locale = os.getenv("LC_ALL") or ""
  if locale == "" then locale = os.getenv("LANG") or "" end -- LC_ALL can be set but empty
  local full, short = locale:match("^(%a+_%a+)"), locale:match("^(%a+)")
  return files[full] and full or files[short] and short or "en"
end

-- Returns a text. {name} in the text is replaced by values.name.
function Lang.get(key, values)
  local t = text[key]
  if values then t = t:gsub("{(%w+)}", function(k) return values[k] and tostring(values[k]) end) end
  return t
end

-- Optional "font = file.ttf" line, for alphabets that the built-in fonts do not have.
-- Returns the font as file data, or nil.
function Lang.font()
  local name = files[Lang.code].font
  if not name or name:find("/", 1, true) then return end
  local content = readOutside(name) or love.filesystem.read(name)
  return content and love.filesystem.newFileData(content, name)
end

return Lang
