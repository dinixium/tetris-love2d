local script_path = arg[0]
local root = script_path:match("^(.*)/%.github/scripts/[^/]+$")
if not root or root == "" then
  root = "."
end

local love_version = "11.5"
local LINUX_SHA256 = "65a673406431eff7167a15a032bf7a2e4ba50108e091eb7b176465831f9b5e00"
local WINDOWS_SHA256 = "ba6e56be2685e53c817749c4a5007f51137136fe5a3ab64920508babc2e74369"
local MACOS_SHA256 = "6795bb3a1656af6a2fdfe741e150787b481886d3a280327a261a3fdded586913"
local APPIMAGETOOL_URL = "https://github.com/AppImage/AppImageKit/releases/download/continuous/appimagetool-x86_64.AppImage"
local APPIMAGETOOL_SHA256 = "b90f4a8b18967545fda78a445b27680a1642f1ef9488ced28b65398f2be7add2"

local function absolute(path)
  if path:sub(1, 1) == "/" then
    return path
  end
  local handle = io.popen("pwd")
  local cwd = handle:read("*a"):match("%S+")
  handle:close()
  return cwd .. "/" .. path
end

root = absolute(root)

local function quote(value)
  return "'" .. tostring(value):gsub("'", "'\\''") .. "'"
end

local function run(command)
  local result = os.execute(command)
  if not result or result == false or (type(result) == "number" and result ~= 0) then
    error("Command failed: " .. command)
  end
end

local function exists(path)
  local handle = io.open(path, "rb")
  if handle then
    handle:close()
    return true
  end
  return false
end

local function mkdir(path)
  run("mkdir -p " .. quote(path))
end

local function read_file(path)
  local handle = assert(io.open(path, "rb"))
  local data = handle:read("*a")
  handle:close()
  return data
end

local function write_file(path, data)
  local handle = assert(io.open(path, "wb"))
  handle:write(data)
  handle:close()
end

local function copy_file(source, destination)
  write_file(destination, read_file(source))
end

local function concat_files(destination, inputs)
  local output = assert(io.open(destination, "wb"))
  for _, input in ipairs(inputs) do
    local handle = assert(io.open(input, "rb"))
    while true do
      local block = handle:read(1024 * 1024)
      if not block then
        break
      end
      output:write(block)
    end
    handle:close()
  end
  output:close()
end

local function sha256(path)
  local handle = io.popen("sha256sum " .. quote(path))
  local output = handle:read("*a")
  handle:close()
  return output:match("^(%x+)")
end

local function download(url, destination, expected_sha256)
  if exists(destination) and sha256(destination) == expected_sha256 then
    return
  end
  local repository, tag, asset = url:match("https://github.com/([^/]+/[^/]+)/releases/download/([^/]+)/(.+)$")
  if not repository then
    error("Unsupported download URL: " .. url)
  end
  run("gh release download " .. quote(tag) .. " --repo " .. quote(repository) .. " --pattern " .. quote(asset) .. " --output " .. quote(destination))
  local actual = sha256(destination)
  if actual ~= expected_sha256 then
    error("SHA-256 mismatch for " .. url .. ": expected " .. expected_sha256 .. ", got " .. tostring(actual))
  end
end

local function extract_zip(archive, destination)
  mkdir(destination)
  run("unzip -q " .. quote(archive) .. " -d " .. quote(destination))
end

local function zip_directory(parent, dirname, output)
  run("cd " .. quote(parent) .. " && zip -y -q -r " .. quote(output) .. " " .. quote(dirname))
end

local function create_love(output)
  run("cd " .. quote(root) .. " && zip -q -r " .. quote(output) .. " main.lua conf.lua README.md assets")
end

local function create_source_tarball(output)
  local handle = io.popen("git -C " .. quote(root) .. " write-tree")
  local tree = handle:read("*a"):match("%S+")
  handle:close()
  run("git -C " .. quote(root) .. " archive --format=tar.gz --prefix=tetris-love2d/ -o " .. quote(output) .. " " .. tree)
end

local function build_windows(work, love_file, output)
  local asset = "love-" .. love_version .. "-win64.zip"
  local archive = work .. "/windows.zip"
  download("https://github.com/love2d/love/releases/download/" .. love_version .. "/" .. asset, archive, WINDOWS_SHA256)
  extract_zip(archive, work .. "/windows")
  local runtime = work .. "/windows/love-" .. love_version .. "-win64"
  concat_files(runtime .. "/tetris.exe", {runtime .. "/love.exe", love_file})
  os.remove(runtime .. "/love.exe")
  if exists(runtime .. "/lovec.exe") then
    os.remove(runtime .. "/lovec.exe")
  end
  local dirname = "tetris-windows-x86_64"
  assert(os.rename(runtime, work .. "/windows/" .. dirname))
  zip_directory(work .. "/windows", dirname, output)
end

local function replace_plist(content, key, value)
  local pattern = "(<key>" .. key .. "</key>%s*<string>)[^<]*(</string>)"
  local updated, count = content:gsub(pattern, "%1" .. value .. "%2")
  if count == 0 then
    error("Could not update plist key: " .. key)
  end
  return updated
end

local function build_macos(work, love_file, output)
  local asset = "love-" .. love_version .. "-macos.zip"
  local archive = work .. "/macos.zip"
  download("https://github.com/love2d/love/releases/download/" .. love_version .. "/" .. asset, archive, MACOS_SHA256)
  extract_zip(archive, work .. "/macos")
  local app = work .. "/macos/love.app"
  copy_file(love_file, app .. "/Contents/Resources/tetris.love")
  local plist_path = app .. "/Contents/Info.plist"
  local plist = read_file(plist_path)
  plist = replace_plist(plist, "CFBundleName", "Tetris")
  plist = replace_plist(plist, "CFBundleIdentifier", "com.dinxium.tetris")
  write_file(plist_path, plist)
  assert(os.rename(app, work .. "/macos/Tetris.app"))
  zip_directory(work .. "/macos", "Tetris.app", output)
end

local function extract_appimage(appimage, work)
  mkdir(work)
  run("chmod +x " .. quote(appimage))
  run("cd " .. quote(work) .. " && " .. quote(appimage) .. " --appimage-extract > /dev/null 2>&1")
  return work .. "/squashfs-root"
end

local function build_linux(work, love_file, output)
  local asset = "love-" .. love_version .. "-x86_64.AppImage"
  local appimage = work .. "/love.AppImage"
  download("https://github.com/love2d/love/releases/download/" .. love_version .. "/" .. asset, appimage, LINUX_SHA256)
  local app_dir = extract_appimage(appimage, work .. "/linux")
  copy_file(love_file, app_dir .. "/tetris.love")
  local apprun = app_dir .. "/AppRun"
  local content = read_file(apprun)
  local updated, count = content:gsub('#FUSE_PATH="%$APPDIR/my_game%.love"', 'FUSE_PATH="$APPDIR/tetris.love"')
  if count == 0 then
    error("Could not configure AppRun for the fused game")
  end
  write_file(apprun, updated)
  local tool = work .. "/appimagetool.AppImage"
  download(APPIMAGETOOL_URL, tool, APPIMAGETOOL_SHA256)
  local tool_dir = extract_appimage(tool, work .. "/appimagetool")
  local tool_run = tool_dir .. "/AppRun"
  if exists(output) then
    os.remove(output)
  end
  run("cd " .. quote(work .. "/linux") .. " && ARCH=x86_64 /bin/sh " .. quote(tool_run) .. " --no-appstream " .. quote(app_dir) .. " " .. quote(output))
  run("chmod +x " .. quote(output))
end

local function write_checksums(output)
  local handle = io.popen("find " .. quote(output) .. " -maxdepth 1 -type f -printf '%f\\n'")
  local names = {}
  for name in handle:lines() do
    if name ~= "SHA256SUMS" then
      names[#names + 1] = name
    end
  end
  handle:close()
  table.sort(names)
  local lines = {}
  for _, name in ipairs(names) do
    lines[#lines + 1] = sha256(output .. "/" .. name) .. "  " .. name
  end
  write_file(output .. "/SHA256SUMS", table.concat(lines, "\n") .. "\n")
end

local output = "dist"
local index = 1
while index <= #arg do
  if arg[index] == "--love-version" then
    love_version = arg[index + 1]
    index = index + 2
  elseif arg[index] == "--output" then
    output = arg[index + 1]
    index = index + 2
  else
    error("Unknown argument: " .. tostring(arg[index]))
  end
end

if love_version ~= "11.5" then
  error("Pinned release hashes require --love-version 11.5")
end

output = absolute(output)
mkdir(output)
local work = os.tmpname()
os.remove(work)
mkdir(work)
local love_file = output .. "/tetris.love"
create_love(love_file)
create_source_tarball(output .. "/tetris-source.tar.gz")
build_windows(work, love_file, output .. "/tetris-windows-x86_64.zip")
build_macos(work, love_file, output .. "/tetris-macos-universal.zip")
build_linux(work, love_file, output .. "/tetris-linux-x86_64.AppImage")
write_checksums(output)
run("rm -rf " .. quote(work))
local handle = io.popen("find " .. quote(output) .. " -maxdepth 1 -type f -printf '%f\\n'")
for name in handle:lines() do
  print(name)
end
handle:close()
