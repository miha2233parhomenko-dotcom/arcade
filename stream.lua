local dfpwm = require "cc.audio.dfpwm"

local VIDEO_URL = "https://githubusercontent.com"
local AUDIO_URL = "https://githubusercontent.com"

local monitor = peripheral.find("monitor")
local speaker = peripheral.find("speaker")
local screen = monitor or term

if monitor then
    monitor.setTextScale(0.5)
end

-- Загрузка видео
print("Downloading video...")
local file, err = assert(http.get(VIDEO_URL, nil, true))
if file.read(4) ~= "32VD" then file.close() error("Not a 32vid file") end

local width, height, fps, nStreams, flags = ("<HHBBH"):unpack(file.read(8))
local hexstr = "0123456789abcdef"
local video

for _ = 1, nStreams do
    local size, nFrames, frameType = ("<IIB"):unpack(file.read(9))
    if frameType == 0 and not video then
        local data = file.read(size)
        video = {}
        local pos = 1
        for i = 1, nFrames do
            if i % 100 == 0 then sleep(0) end
            local frame = {palette = {}}
            local tmp, tmppos = 0, 0
            local use5bit, customcompress = bit32.btest(flags, 16), bit32.band(flags, 3) == 3
            local codetree = {}
            local solidchar, runlen
            local function readField(isColor)
                if customcompress then
                    if runlen then
                        local c = solidchar
                        runlen = runlen - 1
                        if runlen == 0 then runlen = nil end
                        return c
                    end
                    if not isColor and solidchar then return solidchar end
                    local node = codetree
                    while true do
                        local n = bit32.extract(tmp, tmppos, 1)
                        tmppos = tmppos - 1
                        if tmppos < 0 then tmp, pos, tmppos = data:byte(pos), pos + 1, 7 end
                        if type(node[n]) == "number" then
                            local c = node[n]
                            if isColor then
                                if c > 15 then runlen = 2^(c-15)-1 return assert(solidchar)
                                else solidchar = c end
                            end
                            return c
                        else node = node[n] end
                    end
                else
                    local n
                    if tmppos * 5 + 5 > 32 then n = bit32.extract(math.floor(tmp / 0x1000000), tmppos * 5 - 24, 5)
                    else n = bit32.extract(tmp, tmppos * 5, 5) end
                    tmppos = tmppos - 1
                    if tmppos < 0 then tmp, pos = (">I5"):unpack(data, pos) tmppos = 7 end
                    return n
                end
            end
            if customcompress then
                local bitlen = {}
                if use5bit then
                    for j = 0, 15 do
                        bitlen[j*2+1], bitlen[j*2+2] = {s = j*2, l = bit32.rshift(data:byte(pos+j), 4)}, {s = j*2+1, l = bit32.band(data:byte(pos+j), 0x0F)}
                    end
                    pos = pos + 16
                else
                    for j = 0, 7 do
                        tmp, pos = (">I5"):unpack(data, pos)
                        bitlen[j*8+1] = {s = j*8+1, l = math.floor(tmp / 0x800000000)}
                        bitlen[j*8+2] = {s = j*8+2, l = math.floor(tmp / 0x40000000) % 32}
                        for k = 3, 8 do bitlen[j*8+k] = {s = j*8+k, l = bit32.extract(tmp, (8-k)*5, 5)} end
                    end
                end
                local j = 1
                while j <= #bitlen do
                    if bitlen[j].l == 0 then table.remove(bitlen, j) else j = j + 1 end
                end
                if #bitlen == 0 then
                    solidchar = data:byte(pos)
                    pos = pos + 1
                else
                    table.sort(bitlen, function(a, b) if a.l == b.l then return a.s < b.s else return a.l < b.l end end)
                    bitlen[1].c = 0
                    for j = 2, #bitlen do bitlen[j].c = bit32.lshift(bitlen[j-1].c + 1, bitlen[j].l - bitlen[j-1].l) end
                    for j = 1, #bitlen do
                        local c = bitlen[j].c
                        local node = codetree
                        for k = bitlen[j].l - 1, 1, -1 do
                            local n = bit32.extract(c, k, 1)
                            if not node[n] then node[n] = {} end
                            node = node[n]
                        end
                        node[bit32.extract(c, 0, 1)] = bitlen[j].s
                    end
                    tmp, tmppos, pos = data:byte(pos), 7, pos + 1
                end
            else readField() end
            for y = 1, height do
                local line = {"", "", "", {}}
                for x = 1, width do
                    local n = readField()
                    line[1] = line[1] .. string.char(128 + (n % 0x20))
                    line[4][x] = bit32.btest(n, 0x20)
                end
                frame[y] = line
            end
            if customcompress then
                if tmppos == 7 then pos = pos - 1 end
                codetree = {}
                local bitlen = {}
                for j = 0, 11 do
                    bitlen[j*2+1], bitlen[j*2+2] = {s = j*2, l = bit32.rshift(data:byte(pos+j), 4)}, {s = j*2+1, l = bit32.band(data:byte(pos+j), 0x0F)}
                end
                pos = pos + 12
                local j = 1
                while j <= #bitlen do
                    if bitlen[j].l == 0 then table.remove(bitlen, j) else j = j + 1 end
                end
                if #bitlen == 0 then
                    solidchar = data:byte(pos)
                    pos = pos + 1
                    runlen = math.huge
                else
                    table.sort(bitlen, function(a, b) if a.l == b.l then return a.s < b.s else return a.l < b.l end end)
                    bitlen[1].c = 0
                    for j = 2, #bitlen do bitlen[j].c = bit32.lshift(bitlen[j-1].c + 1, bitlen[j].l - bitlen[j-1].l) end
                    for j = 1, #bitlen do
                        local c = bitlen[j].c
                        local node = codetree
                        for k = bitlen[j].l - 1, 1, -1 do
                            local n = bit32.extract(c, k, 1)
                            if not node[n] then node[n] = {} end
                            node = node[n]
                        end
                        node[bit32.extract(c, 0, 1)] = bitlen[j].s
                    end
                    tmp, tmppos, pos = data:byte(pos), 7, pos + 1
                end
                for y = 1, height do
                    local line = frame[y]
                    for x = 1, width do
                        local c = readField(true)
                        line[2] = line[2] .. hexstr:sub(c+1, c+1)
                    end
                end
                runlen = nil
                for y = 1, height do
                    local line = frame[y]
                    for x = 1, width do
                        local c = readField(true)
                        line[3] = line[3] .. hexstr:sub(c+1, c+1)
                    end
                end
                if tmppos == 7 then pos = pos - 1 end
            else
                for y = 1, height do
                    local line = frame[y]
                    for x = 1, width do
                        local c = data:byte(pos)
                        pos = pos + 1
                        if line[4][x] then c = bit32.bor(bit32.band(bit32.lshift(c, 4), 0xF0), bit32.rshift(c, 4)) end
                        line[2] = line[2] .. hexstr:sub(bit32.band(c, 15)+1, bit32.band(c, 15)+1)
                        line[3] = line[3] .. hexstr:sub(bit32.rshift(c, 4)+1, bit32.rshift(c, 4)+1)
                    end
                    line[4] = nil
                end
            end
            for n = 1, 16 do frame.palette[n], pos = {data:byte(pos) / 255, data:byte(pos+1) / 255, data:byte(pos+2) / 255}, pos + 3 end
            video[i] = frame
        end
    else
        file.read(size)
    end
end
file.close()

-- Загрузка отдельного аудио DFPWM
print("Downloading audio...")
local afile = http.get(AUDIO_URL, nil, true)
local audioChunks = {}
if afile then
    local decoder = dfpwm.make_decoder()
    while true do
        local chunk = afile.read(16 * 1024)
        if not chunk then break end
        table.insert(audioChunks, decoder(chunk))
    end
    afile.close()
end

-- Воспроизведение видео и звука параллельно
screen.clear()
parallel.waitForAll(
    function()
        local start = os.epoch("utc")
        for f, image in ipairs(video) do
            for i, v in ipairs(image.palette) do
                screen.setPaletteColor(2^(i-1), table.unpack(v))
            end
            for y, r in ipairs(image) do
                screen.setCursorPos(1, y)
                screen.blit(table.unpack(r))
            end
            while os.epoch("utc") < start + (f + 1) / fps * 1000 do
                sleep(1 / fps)
            end
        end
    end,
    function()
        if not speaker or #audioChunks == 0 then return end
        for _, buffer in ipairs(audioChunks) do
            while not speaker.playAudio(buffer) do
                repeat
                    local _, sp = os.pullEvent("speaker_audio_empty")
                until sp == peripheral.getName(speaker)
            end
        end
    end
)

for i = 0, 15 do screen.setPaletteColor(2^i, term.nativePaletteColor(2^i)) end
screen.setBackgroundColor(colors.black)
screen.setTextColor(colors.white)
screen.clear()
