-- [GUIDE] AeroUI.luau - shared UI library for all Aero scripts

-- [GUIDE] MAP (quick jumps - line numbers approximate; re-run map script after big edits):
-- [GUIDE] MAP: State/Config defaults = (search for this keyword; may be named differently)
-- [GUIDE] MAP: Helper functions = (search for this keyword; may be named differently)
-- [GUIDE] MAP: UI window creation = (search for this keyword; may be named differently)
-- [GUIDE] MAP: First tab = (search for this keyword; may be named differently)
-- [GUIDE] MAP: Background loops/tasks = (search for this keyword; may be named differently)
-- [GUIDE] To add a feature: (1) add a State flag/default, (2) add a UI control in the right tab, (3) add logic in a loop or handler that reads the flag.
-- [GUIDE] To debug: print/check State values -> check the loop/handler using them -> check the Remote/Service call.
-- [GUIDE] This file is loaded by game scripts via: loadstring(game:HttpGet(url))()
-- [GUIDE] Edit UI components/behavior here. Per-game logic lives in the other .luau files.
-- [GUIDE] Public API: Library:CreateWindow(...), Window:MakeTab(...), :AddSection/:AddToggle/:AddButton/:AddSlider/:AddDropdown/:AddTextbox/:AddLabel/:AddParagraph, plus Library.Flags/Options/Theme/SaveConfig/LoadConfig.

local GENV = (type(getgenv) == "function" and getgenv()) or _G
local cloneref = cloneref or function(o)
	return o
end
local Players = cloneref(game:GetService("Players"))
local UserInputService = cloneref(game:GetService("UserInputService"))
local TweenService = cloneref(game:GetService("TweenService"))
local RunService = cloneref(game:GetService("RunService"))
local HttpService = cloneref(game:GetService("HttpService"))
local TextService = cloneref(game:GetService("TextService"))
local CoreGui = cloneref(game:GetService("CoreGui"))
local StatsService = cloneref(game:GetService("Stats"))
local MarketplaceService = cloneref(game:GetService("MarketplaceService"))
local TeleportService = cloneref(game:GetService("TeleportService"))
local LocalPlayer = Players.LocalPlayer

local Library = {
	Version = "1.1.0",
	Options = {},
	Flags = {},
	Connections = {},
	Registry = {},
	SearchIndex = {},
	Buttons = {},
	Folder = "Aero",
	Unloaded = false,
	OpenPopup = nil,
	CollapseDefault = false,
	CollapseFile = "Aero/sections.json",
	Theme = {},
	ThemeName = "Mono",
	ToggleKey = Enum.KeyCode.RightShift,
	Glow = { Window = false, Element = true },
	Opacity = { Card = 1, Window = 1 },
	Gradient = { Accent = false, Angle = 45, Shimmer = false, Window = false },
	Started = os.clock(),
	DragCards = true,
	LoadingConfig = false,
	AutosavePending = false,
	LoadedConfig = nil,
	AutoloadName = nil,
}
Library._SourceURL = nil
Library._ConfigKeybinds = true
GENV._ZeroLibrary = Library

-- Any option write marks the loaded config dirty. Autosave is debounced in
-- Library:AutosaveConfig() and skipped while a config is being applied.
setmetatable(Library.Flags, {
	__newindex = function(t, key, value)
		rawset(t, key, value)
		if not Library.LoadingConfig and not Library.Unloaded and Library.AutosaveConfig then
			Library:AutosaveConfig()
		end
	end,
})

local function Connect(signal, fn)
	local c = signal:Connect(fn)
	table.insert(Library.Connections, c)
	return c
end

local function Tween(obj, props, t, style, dir)
	local tw = TweenService:Create(
		obj,
		TweenInfo.new(t or 0.18, style or Enum.EasingStyle.Quart, dir or Enum.EasingDirection.Out),
		props
	)
	tw:Play()
	return tw
end

local EASE = {
	Hover = { 0.1, Enum.EasingStyle.Quart },
	Check = { 0.085, Enum.EasingStyle.Circular },
	Collapse = { 0.2, Enum.EasingStyle.Quint },
	Drop = { 0.12, Enum.EasingStyle.Quart },
	Appear = { 0.16, Enum.EasingStyle.Quart },
	Pop = { 0.18, Enum.EasingStyle.Back },
	Bar = { 0.07, Enum.EasingStyle.Quad },
	Nudge = { 0.05, Enum.EasingStyle.Quad },
}
local function Ease(obj, props, kind)
	local e = EASE[kind]
	return Tween(obj, props, e[1], e[2])
end

local function ScaleIn(obj, from, kind)
	local sc = obj:FindFirstChildOfClass("UIScale") or Instance.new("UIScale", obj)
	sc.Scale = from
	return Ease(sc, { Scale = 1 }, kind)
end
local function Appear(obj)
	return ScaleIn(obj, 0.95, "Appear")
end
local function Pop(obj)
	return ScaleIn(obj, 0.85, "Pop")
end

local function Themed(obj, props)
	Library.Registry[obj] = props
	for prop, key in props do
		if Library.Theme[key] then
			obj[prop] = Library.Theme[key]
		end
	end
	return obj
end

local function Create(class, props, children)
	local o = Instance.new(class)
	local theme = props.Theme
	for k, v in props do
		if k ~= "Parent" and k ~= "Theme" then
			o[k] = v
		end
	end
	if theme then
		Themed(o, theme)
	end
	for _, c in children or {} do
		c.Parent = o
	end
	if props.Parent then
		o.Parent = props.Parent
	end
	return o
end

Library.Glows = {}
local HAS_SHADOW = pcall(function()
	local s = Instance.new("UIShadow")
	s:Destroy()
end)

function Library:AddGlow(target, strength)
	if not HAS_SHADOW then
		return nil
	end
	local shadow = Instance.new("UIShadow")
	shadow.Color = self.Theme.Accent
	shadow.Transparency = strength or 0.5
	shadow.Spread = UDim2.fromOffset(1, 1)
	shadow.Offset = UDim2.new()
	pcall(function()
		shadow.BlurRadius = UDim.new(0, 8)
	end)
	shadow.ZIndex = -1
	shadow.Enabled = false
	shadow.Parent = target
	self.Glows[shadow] = { strength = strength or 0.5, lit = false }
	return shadow
end

function Library:SetGlow(shadow, lit)
	local info = shadow and self.Glows[shadow]
	if not info then
		return
	end
	info.lit = lit
	shadow.Color = self.Theme.Accent
	shadow.Enabled = lit and self.Glow.Element
end

function Library:ApplyGlow()
	for shadow, info in self.Glows do
		if shadow.Parent then
			shadow.Color = self.Theme.Accent
			shadow.Enabled = info.lit and self.Glow.Element
		else
			self.Glows[shadow] = nil
		end
	end
end

local function Corner(o, r)
	return Create("UICorner", { CornerRadius = UDim.new(0, r or 6), Parent = o })
end
local function Pad(o, l, r, t, b)
	return Create("UIPadding", {
		PaddingLeft = UDim.new(0, l or 0),
		PaddingRight = UDim.new(0, r or l or 0),
		PaddingTop = UDim.new(0, t or l or 0),
		PaddingBottom = UDim.new(0, b or t or l or 0),
		Parent = o,
	})
end
local function List(o, pad, dir, halign, valign)
	return Create("UIListLayout", {
		Padding = UDim.new(0, pad or 0),
		FillDirection = dir or Enum.FillDirection.Vertical,
		SortOrder = Enum.SortOrder.LayoutOrder,
		HorizontalAlignment = halign or Enum.HorizontalAlignment.Left,
		VerticalAlignment = valign or Enum.VerticalAlignment.Top,
		Parent = o,
	})
end

local FAMILIES = {
	["Builder Sans"] = "rbxasset://fonts/families/BuilderSans.json",
	["Roboto"] = "rbxasset://fonts/families/Roboto.json",
	["Gotham"] = "rbxasset://fonts/families/GothamSSm.json",
	["Montserrat"] = "rbxasset://fonts/families/Montserrat.json",
	["Ubuntu"] = "rbxasset://fonts/families/Ubuntu.json",
}
local FONT = {}
local FontTargets = {}
local function BuildFonts(family)
	local path = FAMILIES[family] or FAMILIES["Builder Sans"]
	FONT.Regular, FONT.Medium, FONT.SemiBold, FONT.Bold =
		Font.new(path, Enum.FontWeight.Regular),
		Font.new(path, Enum.FontWeight.Medium),
		Font.new(path, Enum.FontWeight.SemiBold),
		Font.new(path, Enum.FontWeight.Bold)
end
BuildFonts("Roboto")
Library.FontNames = { "Roboto", "Builder Sans", "Gotham", "Montserrat", "Ubuntu" }
function Library:SetFont(family)
	local was = { Regular = FONT.Regular, Medium = FONT.Medium, SemiBold = FONT.SemiBold, Bold = FONT.Bold }
	BuildFonts(family)
	for obj, weight in FontTargets do
		if obj.Parent then
			obj.FontFace = FONT[weight]
		else
			FontTargets[obj] = nil
		end
	end
end

local function TextWidth(text, size, font)
	local ok, v = pcall(function()
		local p = Instance.new("GetTextBoundsParams")
		p.Text, p.Font, p.Size, p.Width = text, font or FONT.Medium, size, 10000
		return TextService:GetTextBoundsAsync(p).X
	end)
	return ok and v or #text * size * 0.5
end

local function Label(props)
	props.BackgroundTransparency = 1
	props.FontFace = props.FontFace or FONT.Medium
	props.TextSize = props.TextSize or 14
	props.TextXAlignment = props.TextXAlignment or Enum.TextXAlignment.Left
	props.Theme = props.Theme or { TextColor3 = "Text" }
	local lbl = Create("TextLabel", props)
	for w, f in FONT do
		if f == props.FontFace then
			FontTargets[lbl] = w
			break
		end
	end
	return lbl
end

local ICONS = {
	["accessibility"] = 10709751939,
	["activity"] = 10709752035,
	["air-vent"] = 10709752131,
	["airplay"] = 10709752254,
	["alarm-check"] = 10709752405,
	["alarm-clock"] = 10709752630,
	["alarm-clock-off"] = 10709752508,
	["alarm-minus"] = 10709752732,
	["alarm-plus"] = 10709752825,
	["album"] = 10709752906,
	["alert-circle"] = 10709752996,
	["alert-octagon"] = 10709753064,
	["alert-triangle"] = 10709753149,
	["align-center"] = 10709753570,
	["align-center-horizontal"] = 10709753272,
	["align-center-vertical"] = 10709753421,
	["align-end-horizontal"] = 10709753692,
	["align-end-vertical"] = 10709753808,
	["align-horizontal-distribute-center"] = 10747779791,
	["align-horizontal-distribute-end"] = 10747784534,
	["align-horizontal-distribute-start"] = 10709754118,
	["align-horizontal-justify-center"] = 10709754204,
	["align-horizontal-justify-end"] = 10709754317,
	["align-horizontal-justify-start"] = 10709754436,
	["align-horizontal-space-around"] = 10709754590,
	["align-horizontal-space-between"] = 10709754749,
	["align-justify"] = 10709759610,
	["align-left"] = 10709759764,
	["align-right"] = 10709759895,
	["align-start-horizontal"] = 10709760051,
	["align-start-vertical"] = 10709760244,
	["align-vertical-distribute-center"] = 10709760351,
	["align-vertical-distribute-end"] = 10709760434,
	["align-vertical-distribute-start"] = 10709760612,
	["align-vertical-justify-center"] = 10709760814,
	["align-vertical-justify-end"] = 10709761003,
	["align-vertical-justify-start"] = 10709761176,
	["align-vertical-space-around"] = 10709761324,
	["align-vertical-space-between"] = 10709761434,
	["anchor"] = 10709761530,
	["angry"] = 10709761629,
	["annoyed"] = 10709761722,
	["aperture"] = 10709761813,
	["apple"] = 10709761889,
	["archive"] = 10709762233,
	["archive-restore"] = 10709762058,
	["armchair"] = 10709762327,
	["arrow-big-down"] = 10747796644,
	["arrow-big-left"] = 10709762574,
	["arrow-big-right"] = 10709762727,
	["arrow-big-up"] = 10709762879,
	["arrow-down"] = 10709767827,
	["arrow-down-circle"] = 10709763034,
	["arrow-down-left"] = 10709767656,
	["arrow-down-right"] = 10709767750,
	["arrow-left"] = 10709768114,
	["arrow-left-circle"] = 10709767936,
	["arrow-left-right"] = 10709768019,
	["arrow-right"] = 10709768347,
	["arrow-right-circle"] = 10709768226,
	["arrow-up"] = 10709768939,
	["arrow-up-circle"] = 10709768432,
	["arrow-up-down"] = 10709768538,
	["arrow-up-left"] = 10709768661,
	["arrow-up-right"] = 10709768787,
	["asterisk"] = 10709769095,
	["at-sign"] = 10709769286,
	["award"] = 10709769406,
	["axe"] = 10709769508,
	["axis-3d"] = 10709769598,
	["baby"] = 10709769732,
	["backpack"] = 10709769841,
	["baggage-claim"] = 10709769935,
	["banana"] = 10709770005,
	["banknote"] = 10709770178,
	["bar-chart"] = 10709773755,
	["bar-chart-2"] = 10709770317,
	["bar-chart-3"] = 10709770431,
	["bar-chart-4"] = 10709770560,
	["bar-chart-horizontal"] = 10709773669,
	["barcode"] = 10747360675,
	["baseline"] = 10709773863,
	["bath"] = 10709773963,
	["battery"] = 10709774640,
	["battery-charging"] = 10709774068,
	["battery-full"] = 10709774206,
	["battery-low"] = 10709774370,
	["battery-medium"] = 10709774513,
	["beaker"] = 10709774756,
	["bed"] = 10709775036,
	["bed-double"] = 10709774864,
	["bed-single"] = 10709774968,
	["beer"] = 10709775167,
	["bell"] = 10709775704,
	["bell-minus"] = 10709775241,
	["bell-off"] = 10709775320,
	["bell-plus"] = 10709775448,
	["bell-ring"] = 10709775560,
	["bike"] = 10709775894,
	["binary"] = 10709776050,
	["bitcoin"] = 10709776126,
	["bluetooth"] = 10709776655,
	["bluetooth-connected"] = 10709776240,
	["bluetooth-off"] = 10709776344,
	["bluetooth-searching"] = 10709776501,
	["bold"] = 10747813908,
	["bomb"] = 10709781460,
	["bone"] = 10709781605,
	["book"] = 10709781824,
	["book-open"] = 10709781717,
	["bookmark"] = 10709782154,
	["bookmark-minus"] = 10709781919,
	["bookmark-plus"] = 10709782044,
	["bot"] = 10709782230,
	["box"] = 10709782497,
	["box-select"] = 10709782342,
	["boxes"] = 10709782582,
	["briefcase"] = 10709782662,
	["brush"] = 10709782758,
	["bug"] = 10709782845,
	["building"] = 10709783051,
	["building-2"] = 10709782939,
	["bus"] = 10709783137,
	["cake"] = 10709783217,
	["calculator"] = 10709783311,
	["calendar"] = 10709789505,
	["calendar-check"] = 10709783474,
	["calendar-check-2"] = 10709783392,
	["calendar-clock"] = 10709783577,
	["calendar-days"] = 10709783673,
	["calendar-heart"] = 10709783835,
	["calendar-minus"] = 10709783959,
	["calendar-off"] = 10709788784,
	["calendar-plus"] = 10709788937,
	["calendar-range"] = 10709789053,
	["calendar-search"] = 10709789200,
	["calendar-x"] = 10709789407,
	["calendar-x-2"] = 10709789329,
	["camera"] = 10709789686,
	["camera-off"] = 10747822677,
	["car"] = 10709789810,
	["carrot"] = 10709789960,
	["cast"] = 10709790097,
	["charge"] = 10709790202,
	["check"] = 10709790644,
	["check-circle"] = 10709790387,
	["check-circle-2"] = 10709790298,
	["check-square"] = 10709790537,
	["chef-hat"] = 10709790757,
	["cherry"] = 10709790875,
	["chevron-down"] = 10709790948,
	["chevron-first"] = 10709791015,
	["chevron-last"] = 10709791130,
	["chevron-left"] = 10709791281,
	["chevron-right"] = 10709791437,
	["chevron-up"] = 10709791523,
	["chevrons-down"] = 10709796864,
	["chevrons-down-up"] = 10709791632,
	["chevrons-left"] = 10709797151,
	["chevrons-left-right"] = 10709797006,
	["chevrons-right"] = 10709797382,
	["chevrons-right-left"] = 10709797274,
	["chevrons-up"] = 10709797622,
	["chevrons-up-down"] = 10709797508,
	["chrome"] = 10709797725,
	["circle"] = 10709798174,
	["circle-dot"] = 10709797837,
	["circle-ellipsis"] = 10709797985,
	["circle-slashed"] = 10709798100,
	["citrus"] = 10709798276,
	["clapperboard"] = 10709798350,
	["clipboard"] = 10709799288,
	["clipboard-check"] = 10709798443,
	["clipboard-copy"] = 10709798574,
	["clipboard-edit"] = 10709798682,
	["clipboard-list"] = 10709798792,
	["clipboard-signature"] = 10709798890,
	["clipboard-type"] = 10709798999,
	["clipboard-x"] = 10709799124,
	["clock"] = 10709805144,
	["clock-1"] = 10709799535,
	["clock-10"] = 10709799718,
	["clock-11"] = 10709799818,
	["clock-12"] = 10709799962,
	["clock-2"] = 10709803876,
	["clock-3"] = 10709803989,
	["clock-4"] = 10709804164,
	["clock-5"] = 10709804291,
	["clock-6"] = 10709804435,
	["clock-7"] = 10709804599,
	["clock-8"] = 10709804784,
	["clock-9"] = 10709804996,
	["cloud"] = 10709806740,
	["cloud-cog"] = 10709805262,
	["cloud-drizzle"] = 10709805371,
	["cloud-fog"] = 10709805477,
	["cloud-hail"] = 10709805596,
	["cloud-lightning"] = 10709805727,
	["cloud-moon"] = 10709805942,
	["cloud-moon-rain"] = 10709805838,
	["cloud-off"] = 10709806060,
	["cloud-rain"] = 10709806277,
	["cloud-rain-wind"] = 10709806166,
	["cloud-snow"] = 10709806374,
	["cloud-sun"] = 10709806631,
	["cloud-sun-rain"] = 10709806475,
	["cloudy"] = 10709806859,
	["clover"] = 10709806995,
	["code"] = 10709810463,
	["code-2"] = 10709807111,
	["codepen"] = 10709810534,
	["codesandbox"] = 10709810676,
	["coffee"] = 10709810814,
	["cog"] = 10709810948,
	["coins"] = 10709811110,
	["columns"] = 10709811261,
	["command"] = 10709811365,
	["compass"] = 10709811445,
	["component"] = 10709811595,
	["concierge-bell"] = 10709811706,
	["connection"] = 10747361219,
	["contact"] = 10709811834,
	["contrast"] = 10709811939,
	["cookie"] = 10709812067,
	["copy"] = 10709812159,
	["copyleft"] = 10709812251,
	["copyright"] = 10709812311,
	["corner-down-left"] = 10709812396,
	["corner-down-right"] = 10709812485,
	["corner-left-down"] = 10709812632,
	["corner-left-up"] = 10709812784,
	["corner-right-down"] = 10709812939,
	["corner-right-up"] = 10709813094,
	["corner-up-left"] = 10709813185,
	["corner-up-right"] = 10709813281,
	["cpu"] = 10709813383,
	["croissant"] = 10709818125,
	["crop"] = 10709818245,
	["cross"] = 10709818399,
	["crosshair"] = 10709818534,
	["crown"] = 10709818626,
	["cup-soda"] = 10709818763,
	["curly-braces"] = 10709818847,
	["currency"] = 10709818931,
	["database"] = 10709818996,
	["delete"] = 10709819059,
	["diamond"] = 10709819149,
	["dice-1"] = 10709819266,
	["dice-2"] = 10709819361,
	["dice-3"] = 10709819508,
	["dice-4"] = 10709819670,
	["dice-5"] = 10709819801,
	["dice-6"] = 10709819896,
	["dices"] = 10723343321,
	["diff"] = 10723343416,
	["disc"] = 10723343537,
	["divide"] = 10723343805,
	["divide-circle"] = 10723343636,
	["divide-square"] = 10723343737,
	["dollar-sign"] = 10723343958,
	["download"] = 10723344270,
	["download-cloud"] = 10723344088,
	["droplet"] = 10723344432,
	["droplets"] = 10734883356,
	["drumstick"] = 10723344737,
	["edit"] = 10734883598,
	["edit-2"] = 10723344885,
	["edit-3"] = 10723345088,
	["egg"] = 10723345518,
	["egg-fried"] = 10723345347,
	["electricity"] = 10723345749,
	["electricity-off"] = 10723345643,
	["equal"] = 10723345990,
	["equal-not"] = 10723345866,
	["eraser"] = 10723346158,
	["euro"] = 10723346372,
	["expand"] = 10723346553,
	["external-link"] = 10723346684,
	["eye"] = 10723346959,
	["eye-off"] = 10723346871,
	["factory"] = 10723347051,
	["fan"] = 10723354359,
	["fast-forward"] = 10723354521,
	["feather"] = 10723354671,
	["figma"] = 10723354801,
	["file"] = 10723374641,
	["file-archive"] = 10723354921,
	["file-audio"] = 10723355148,
	["file-audio-2"] = 10723355026,
	["file-axis-3d"] = 10723355272,
	["file-badge"] = 10723355622,
	["file-badge-2"] = 10723355451,
	["file-bar-chart"] = 10723355887,
	["file-bar-chart-2"] = 10723355746,
	["file-box"] = 10723355989,
	["file-check"] = 10723356210,
	["file-check-2"] = 10723356100,
	["file-clock"] = 10723356329,
	["file-code"] = 10723356507,
	["file-cog"] = 10723356830,
	["file-cog-2"] = 10723356676,
	["file-diff"] = 10723357039,
	["file-digit"] = 10723357151,
	["file-down"] = 10723357322,
	["file-edit"] = 10723357495,
	["file-heart"] = 10723357637,
	["file-image"] = 10723357790,
	["file-input"] = 10723357933,
	["file-json"] = 10723364435,
	["file-json-2"] = 10723364361,
	["file-key"] = 10723364605,
	["file-key-2"] = 10723364515,
	["file-line-chart"] = 10723364725,
	["file-lock"] = 10723364957,
	["file-lock-2"] = 10723364861,
	["file-minus"] = 10723365254,
	["file-minus-2"] = 10723365086,
	["file-output"] = 10723365457,
	["file-pie-chart"] = 10723365598,
	["file-plus"] = 10723365877,
	["file-plus-2"] = 10723365766,
	["file-question"] = 10723365987,
	["file-scan"] = 10723366167,
	["file-search"] = 10723366550,
	["file-search-2"] = 10723366340,
	["file-signature"] = 10723366741,
	["file-spreadsheet"] = 10723366962,
	["file-symlink"] = 10723367098,
	["file-terminal"] = 10723367244,
	["file-text"] = 10723367380,
	["file-type"] = 10723367606,
	["file-type-2"] = 10723367509,
	["file-up"] = 10723367734,
	["file-video"] = 10723373884,
	["file-video-2"] = 10723367834,
	["file-volume"] = 10723374172,
	["file-volume-2"] = 10723374030,
	["file-warning"] = 10723374276,
	["file-x"] = 10723374544,
	["file-x-2"] = 10723374378,
	["files"] = 10723374759,
	["film"] = 10723374981,
	["filter"] = 10723375128,
	["fingerprint"] = 10723375250,
	["flag"] = 10723375890,
	["flag-off"] = 10723375443,
	["flag-triangle-left"] = 10723375608,
	["flag-triangle-right"] = 10723375727,
	["flame"] = 10723376114,
	["flashlight"] = 10723376471,
	["flashlight-off"] = 10723376365,
	["flask-conical"] = 10734883986,
	["flask-round"] = 10723376614,
	["flip-horizontal"] = 10723376884,
	["flip-horizontal-2"] = 10723376745,
	["flip-vertical"] = 10723377138,
	["flip-vertical-2"] = 10723377026,
	["flower"] = 10747830374,
	["flower-2"] = 10723377305,
	["focus"] = 10723377537,
	["folder"] = 10723387563,
	["folder-archive"] = 10723384478,
	["folder-check"] = 10723384605,
	["folder-clock"] = 10723384731,
	["folder-closed"] = 10723384893,
	["folder-cog"] = 10723385213,
	["folder-cog-2"] = 10723385036,
	["folder-down"] = 10723385338,
	["folder-edit"] = 10723385445,
	["folder-heart"] = 10723385545,
	["folder-input"] = 10723385721,
	["folder-key"] = 10723385848,
	["folder-lock"] = 10723386005,
	["folder-minus"] = 10723386127,
	["folder-open"] = 10723386277,
	["folder-output"] = 10723386386,
	["folder-plus"] = 10723386531,
	["folder-search"] = 10723386787,
	["folder-search-2"] = 10723386674,
	["folder-symlink"] = 10723386930,
	["folder-tree"] = 10723387085,
	["folder-up"] = 10723387265,
	["folder-x"] = 10723387448,
	["folders"] = 10723387721,
	["form-input"] = 10723387841,
	["forward"] = 10723388016,
	["frame"] = 10723394389,
	["framer"] = 10723394565,
	["frown"] = 10723394681,
	["fuel"] = 10723394846,
	["function-square"] = 10723395041,
	["gamepad"] = 10723395457,
	["gamepad-2"] = 10723395215,
	["gauge"] = 10723395708,
	["gavel"] = 10723395896,
	["gem"] = 10723396000,
	["ghost"] = 10723396107,
	["gift"] = 10723396402,
	["gift-card"] = 10723396225,
	["git-branch"] = 10723396676,
	["git-branch-plus"] = 10723396542,
	["git-commit"] = 10723396812,
	["git-compare"] = 10723396954,
	["git-fork"] = 10723397049,
	["git-merge"] = 10723397165,
	["git-pull-request"] = 10723397431,
	["git-pull-request-closed"] = 10723397268,
	["git-pull-request-draft"] = 10734884302,
	["glass"] = 10723397788,
	["glass-2"] = 10723397529,
	["glass-water"] = 10723397678,
	["glasses"] = 10723397895,
	["globe"] = 10723404337,
	["globe-2"] = 10723398002,
	["grab"] = 10723404472,
	["graduation-cap"] = 10723404691,
	["grape"] = 10723404822,
	["grid"] = 10723404936,
	["grip-horizontal"] = 10723405089,
	["grip-vertical"] = 10723405236,
	["hammer"] = 10723405360,
	["hand"] = 10723405649,
	["hand-metal"] = 10723405508,
	["hard-drive"] = 10723405749,
	["hard-hat"] = 10723405859,
	["hash"] = 10723405975,
	["haze"] = 10723406078,
	["headphones"] = 10723406165,
	["heart"] = 10723406885,
	["heart-crack"] = 10723406299,
	["heart-handshake"] = 10723406480,
	["heart-off"] = 10723406662,
	["heart-pulse"] = 10723406795,
	["help-circle"] = 10723406988,
	["hexagon"] = 10723407092,
	["highlighter"] = 10723407192,
	["history"] = 10723407335,
	["home"] = 10723407389,
	["hourglass"] = 10723407498,
	["ice-cream"] = 10723414308,
	["image"] = 10723415040,
	["image-minus"] = 10723414487,
	["image-off"] = 10723414677,
	["image-plus"] = 10723414827,
	["import"] = 10723415205,
	["inbox"] = 10723415335,
	["indent"] = 10723415494,
	["indian-rupee"] = 10723415642,
	["infinity"] = 10723415766,
	["info"] = 10723415903,
	["inspect"] = 10723416057,
	["italic"] = 10723416195,
	["japanese-yen"] = 10723416363,
	["joystick"] = 10723416527,
	["key"] = 10723416652,
	["keyboard"] = 10723416765,
	["lamp"] = 10723417513,
	["lamp-ceiling"] = 10723416922,
	["lamp-desk"] = 10723417016,
	["lamp-floor"] = 10723417131,
	["lamp-wall-down"] = 10723417240,
	["lamp-wall-up"] = 10723417356,
	["landmark"] = 10723417608,
	["languages"] = 10723417703,
	["laptop"] = 10723423881,
	["laptop-2"] = 10723417797,
	["lasso"] = 10723424235,
	["lasso-select"] = 10723424058,
	["laugh"] = 10723424372,
	["layers"] = 10723424505,
	["layout"] = 10723425376,
	["layout-dashboard"] = 10723424646,
	["layout-grid"] = 10723424838,
	["layout-list"] = 10723424963,
	["layout-template"] = 10723425187,
	["leaf"] = 10723425539,
	["library"] = 10723425615,
	["life-buoy"] = 10723425685,
	["lightbulb"] = 10723425852,
	["lightbulb-off"] = 10723425762,
	["line-chart"] = 10723426393,
	["link"] = 10723426722,
	["link-2"] = 10723426595,
	["link-2-off"] = 10723426513,
	["list"] = 10723433811,
	["list-checks"] = 10734884548,
	["list-end"] = 10723426886,
	["list-minus"] = 10723426986,
	["list-music"] = 10723427081,
	["list-ordered"] = 10723427199,
	["list-plus"] = 10723427334,
	["list-start"] = 10723427494,
	["list-video"] = 10723427619,
	["list-x"] = 10723433655,
	["loader"] = 10723434070,
	["loader-2"] = 10723433935,
	["locate"] = 10723434557,
	["locate-fixed"] = 10723434236,
	["locate-off"] = 10723434379,
	["lock"] = 10723434711,
	["log-in"] = 10723434830,
	["log-out"] = 10723434906,
	["luggage"] = 10723434993,
	["magnet"] = 10723435069,
	["mail"] = 10734885430,
	["mail-check"] = 10723435182,
	["mail-minus"] = 10723435261,
	["mail-open"] = 10723435342,
	["mail-plus"] = 10723435443,
	["mail-question"] = 10723435515,
	["mail-search"] = 10734884739,
	["mail-warning"] = 10734885015,
	["mail-x"] = 10734885247,
	["mails"] = 10734885614,
	["map"] = 10734886202,
	["map-pin"] = 10734886004,
	["map-pin-off"] = 10734885803,
	["maximize"] = 10734886735,
	["maximize-2"] = 10734886496,
	["medal"] = 10734887072,
	["megaphone"] = 10734887454,
	["megaphone-off"] = 10734887311,
	["meh"] = 10734887603,
	["menu"] = 10734887784,
	["message-circle"] = 10734888000,
	["message-square"] = 10734888228,
	["mic"] = 10734888864,
	["mic-2"] = 10734888430,
	["mic-off"] = 10734888646,
	["microscope"] = 10734889106,
	["microwave"] = 10734895076,
	["milestone"] = 10734895310,
	["minimize"] = 10734895698,
	["minimize-2"] = 10734895530,
	["minus"] = 10734896206,
	["minus-circle"] = 10734895856,
	["minus-square"] = 10734896029,
	["monitor"] = 10734896881,
	["monitor-off"] = 10734896360,
	["monitor-speaker"] = 10734896512,
	["moon"] = 10734897102,
	["more-horizontal"] = 10734897250,
	["more-vertical"] = 10734897387,
	["mountain"] = 10734897956,
	["mountain-snow"] = 10734897665,
	["mouse"] = 10734898592,
	["mouse-pointer"] = 10734898476,
	["mouse-pointer-2"] = 10734898194,
	["mouse-pointer-click"] = 10734898355,
	["move"] = 10734900011,
	["move-3d"] = 10734898756,
	["move-diagonal"] = 10734899164,
	["move-diagonal-2"] = 10734898934,
	["move-horizontal"] = 10734899414,
	["move-vertical"] = 10734899821,
	["music"] = 10734905958,
	["music-2"] = 10734900215,
	["music-3"] = 10734905665,
	["music-4"] = 10734905823,
	["navigation"] = 10734906744,
	["navigation-2"] = 10734906332,
	["navigation-2-off"] = 10734906144,
	["navigation-off"] = 10734906580,
	["network"] = 10734906975,
	["newspaper"] = 10734907168,
	["octagon"] = 10734907361,
	["option"] = 10734907649,
	["outdent"] = 10734907933,
	["package"] = 10734909540,
	["package-2"] = 10734908151,
	["package-check"] = 10734908384,
	["package-minus"] = 10734908626,
	["package-open"] = 10734908793,
	["package-plus"] = 10734909016,
	["package-search"] = 10734909196,
	["package-x"] = 10734909375,
	["paint-bucket"] = 10734909847,
	["paintbrush"] = 10734910187,
	["paintbrush-2"] = 10734910030,
	["palette"] = 10734910430,
	["palmtree"] = 10734910680,
	["paperclip"] = 10734910927,
	["party-popper"] = 10734918735,
	["pause"] = 10734919336,
	["pause-circle"] = 10735024209,
	["pause-octagon"] = 10734919143,
	["pen-tool"] = 10734919503,
	["pencil"] = 10734919691,
	["percent"] = 10734919919,
	["person-standing"] = 10734920149,
	["phone"] = 10734921524,
	["phone-call"] = 10734920305,
	["phone-forwarded"] = 10734920508,
	["phone-incoming"] = 10734920694,
	["phone-missed"] = 10734920845,
	["phone-off"] = 10734921077,
	["phone-outgoing"] = 10734921288,
	["pie-chart"] = 10734921727,
	["piggy-bank"] = 10734921935,
	["pin"] = 10734922324,
	["pin-off"] = 10734922180,
	["pipette"] = 10734922497,
	["pizza"] = 10734922774,
	["plane"] = 10734922971,
	["play"] = 10734923549,
	["play-circle"] = 10734923214,
	["plus"] = 10734924532,
	["plus-circle"] = 10734923868,
	["plus-square"] = 10734924219,
	["podcast"] = 10734929553,
	["pointer"] = 10734929723,
	["pound-sterling"] = 10734929981,
	["power"] = 10734930466,
	["power-off"] = 10734930257,
	["printer"] = 10734930632,
	["puzzle"] = 10734930886,
	["quote"] = 10734931234,
	["radio"] = 10734931596,
	["radio-receiver"] = 10734931402,
	["rectangle-horizontal"] = 10734931777,
	["rectangle-vertical"] = 10734932081,
	["recycle"] = 10734932295,
	["redo"] = 10734932822,
	["redo-2"] = 10734932586,
	["refresh-ccw"] = 10734933056,
	["refresh-cw"] = 10734933222,
	["refrigerator"] = 10734933465,
	["regex"] = 10734933655,
	["repeat"] = 10734933966,
	["repeat-1"] = 10734933826,
	["reply"] = 10734934252,
	["reply-all"] = 10734934132,
	["rewind"] = 10734934347,
	["rocket"] = 10734934585,
	["rocking-chair"] = 10734939942,
	["rotate-3d"] = 10734940107,
	["rotate-ccw"] = 10734940376,
	["rotate-cw"] = 10734940654,
	["rss"] = 10734940825,
	["ruler"] = 10734941018,
	["russian-ruble"] = 10734941199,
	["sailboat"] = 10734941354,
	["save"] = 10734941499,
	["scale"] = 10734941912,
	["scale-3d"] = 10734941739,
	["scaling"] = 10734942072,
	["scan"] = 10734942565,
	["scan-face"] = 10734942198,
	["scan-line"] = 10734942351,
	["scissors"] = 10734942778,
	["screen-share"] = 10734943193,
	["screen-share-off"] = 10734942967,
	["scroll"] = 10734943448,
	["search"] = 10734943674,
	["send"] = 10734943902,
	["separator-horizontal"] = 10734944115,
	["separator-vertical"] = 10734944326,
	["server"] = 10734949856,
	["server-cog"] = 10734944444,
	["server-crash"] = 10734944554,
	["server-off"] = 10734944668,
	["settings"] = 10734950309,
	["settings-2"] = 10734950020,
	["share"] = 10734950813,
	["share-2"] = 10734950553,
	["sheet"] = 10734951038,
	["shield"] = 10734951847,
	["shield-alert"] = 10734951173,
	["shield-check"] = 10734951367,
	["shield-close"] = 10734951535,
	["shield-off"] = 10734951684,
	["shirt"] = 10734952036,
	["shopping-bag"] = 10734952273,
	["shopping-cart"] = 10734952479,
	["shovel"] = 10734952773,
	["shower-head"] = 10734952942,
	["shrink"] = 10734953073,
	["shrub"] = 10734953241,
	["shuffle"] = 10734953451,
	["sidebar"] = 10734954301,
	["sidebar-close"] = 10734953715,
	["sidebar-open"] = 10734954000,
	["sigma"] = 10734954538,
	["signal"] = 10734961133,
	["signal-high"] = 10734954807,
	["signal-low"] = 10734955080,
	["signal-medium"] = 10734955336,
	["signal-zero"] = 10734960878,
	["siren"] = 10734961284,
	["skip-back"] = 10734961526,
	["skip-forward"] = 10734961809,
	["skull"] = 10734962068,
	["slack"] = 10734962339,
	["slash"] = 10734962600,
	["slice"] = 10734963024,
	["sliders"] = 10734963400,
	["sliders-horizontal"] = 10734963191,
	["smartphone"] = 10734963940,
	["smartphone-charging"] = 10734963671,
	["smile"] = 10734964441,
	["smile-plus"] = 10734964188,
	["snowflake"] = 10734964600,
	["sofa"] = 10734964852,
	["sort-asc"] = 10734965115,
	["sort-desc"] = 10734965287,
	["speaker"] = 10734965419,
	["sprout"] = 10734965572,
	["square"] = 10734965702,
	["star"] = 10734966248,
	["star-half"] = 10734965897,
	["star-off"] = 10734966097,
	["stethoscope"] = 10734966384,
	["sticker"] = 10734972234,
	["sticky-note"] = 10734972463,
	["stop-circle"] = 10734972621,
	["stretch-horizontal"] = 10734972862,
	["stretch-vertical"] = 10734973130,
	["strikethrough"] = 10734973290,
	["subscript"] = 10734973457,
	["sun"] = 10734974297,
	["sun-dim"] = 10734973645,
	["sun-medium"] = 10734973778,
	["sun-moon"] = 10734973999,
	["sun-snow"] = 10734974130,
	["sunrise"] = 10734974522,
	["sunset"] = 10734974689,
	["superscript"] = 10734974850,
	["swiss-franc"] = 10734975024,
	["switch-camera"] = 10734975214,
	["sword"] = 10734975486,
	["swords"] = 10734975692,
	["syringe"] = 10734975932,
	["table"] = 10734976230,
	["table-2"] = 10734976097,
	["tablet"] = 10734976394,
	["tag"] = 10734976528,
	["tags"] = 10734976739,
	["target"] = 10734977012,
	["tent"] = 10734981750,
	["terminal"] = 10734982144,
	["terminal-square"] = 10734981995,
	["text-cursor"] = 10734982395,
	["text-cursor-input"] = 10734982297,
	["thermometer"] = 10734983134,
	["thermometer-snowflake"] = 10734982571,
	["thermometer-sun"] = 10734982771,
	["thumbs-down"] = 10734983359,
	["thumbs-up"] = 10734983629,
	["ticket"] = 10734983868,
	["timer"] = 10734984606,
	["timer-off"] = 10734984138,
	["timer-reset"] = 10734984355,
	["toggle-left"] = 10734984834,
	["toggle-right"] = 10734985040,
	["tornado"] = 10734985247,
	["toy-brick"] = 10747361919,
	["train"] = 10747362105,
	["trash"] = 10747362393,
	["trash-2"] = 10747362241,
	["tree-deciduous"] = 10747362534,
	["tree-pine"] = 10747362748,
	["trees"] = 10747363016,
	["trending-down"] = 10747363205,
	["trending-up"] = 10747363465,
	["triangle"] = 10747363621,
	["trophy"] = 10747363809,
	["truck"] = 10747364031,
	["tv"] = 10747364593,
	["tv-2"] = 10747364302,
	["type"] = 10747364761,
	["umbrella"] = 10747364971,
	["underline"] = 10747365191,
	["undo"] = 10747365484,
	["undo-2"] = 10747365359,
	["unlink"] = 10747365771,
	["unlink-2"] = 10747397871,
	["unlock"] = 10747366027,
	["upload"] = 10747366434,
	["upload-cloud"] = 10747366266,
	["usb"] = 10747366606,
	["user"] = 10747373176,
	["user-check"] = 10747371901,
	["user-cog"] = 10747372167,
	["user-minus"] = 10747372346,
	["user-plus"] = 10747372702,
	["user-x"] = 10747372992,
	["users"] = 10747373426,
	["utensils"] = 10747373821,
	["utensils-crossed"] = 10747373629,
	["venetian-mask"] = 10747374003,
	["verified"] = 10747374131,
	["vibrate"] = 10747374489,
	["vibrate-off"] = 10747374269,
	["video"] = 10747374938,
	["video-off"] = 10747374721,
	["view"] = 10747375132,
	["voicemail"] = 10747375281,
	["volume"] = 10747376008,
	["volume-1"] = 10747375450,
	["volume-2"] = 10747375679,
	["volume-x"] = 10747375880,
	["wallet"] = 10747376205,
	["wand"] = 10747376565,
	["wand-2"] = 10747376349,
	["watch"] = 10747376722,
	["waves"] = 10747376931,
	["webcam"] = 10747381992,
	["wifi"] = 10747382504,
	["wifi-off"] = 10747382268,
	["wind"] = 10747382750,
	["wrap-text"] = 10747383065,
	["wrench"] = 10747383470,
	["x"] = 10747384394,
	["x-circle"] = 10747383819,
	["x-octagon"] = 10747384037,
	["x-square"] = 10747384217,
	["zoom-in"] = 10747384552,
	["zoom-out"] = 10747384679,
}

local BF_ICONS = {
	["at-sign"] = 78418522232697,
	["atom"] = 78103215225310,
	["award"] = 108634972828842,
	["axe"] = 86796167900966,
	["banknote"] = 97712788489732,
	["battery"] = 117403242776164,
	["beaker"] = 95721610600008,
	["bell"] = 123130994927055,
	["bell-ring"] = 88427421268311,
	["binoculars"] = 131891142101954,
	["biohazard"] = 126479797612283,
	["bird"] = 133422138891768,
	["bolt"] = 78903857382511,
	["bomb"] = 72916572327175,
	["bone"] = 72210323414819,
	["book"] = 109205447311687,
	["bookmark"] = 137563418751591,
	["bookmark-check"] = 105215459770256,
	["bot"] = 133773993429564,
	["bot-message-square"] = 92510063370273,
	["box"] = 120480840237346,
	["brain"] = 105420065001352,
	["brush"] = 109102738561528,
	["bug"] = 84630028414530,
	["calendar"] = 85791777900932,
	["camera"] = 98791383245014,
	["car"] = 99033543071984,
	["carrot"] = 100708867595226,
	["cat"] = 105691245931464,
	["chart-bar"] = 83919178800535,
	["check"] = 93912665739148,
	["chevron-down"] = 117180161825809,
	["chevron-left"] = 107604297971776,
	["chevron-right"] = 88401619016130,
	["chevron-up"] = 120324504951286,
	["circle"] = 92423141538813,
	["circle-alert"] = 72204937258553,
	["circle-check"] = 138308485898114,
	["circle-x"] = 88505630454141,
	["clock"] = 74192896732547,
	["cloud"] = 111761273650799,
	["code"] = 113882494754985,
	["cog"] = 129338365599931,
	["coins"] = 131492848525143,
	["compass"] = 128758269076563,
	["copy"] = 135359646165693,
	["cpu"] = 120741046380530,
	["crosshair"] = 87144352307029,
	["crown"] = 82713747993935,
	["database"] = 77906713484125,
	["diamond"] = 70536521161980,
	["dna"] = 87098324609177,
	["dog"] = 91021448477196,
	["dollar-sign"] = 102739438416112,
	["download"] = 91190904673424,
	["droplet"] = 112500146951160,
	["egg"] = 92869984203563,
	["expand"] = 93460837745017,
	["external-link"] = 101006435522145,
	["eye"] = 111545834461192,
	["eye-off"] = 101937481624072,
	["feather"] = 125673395695280,
	["file"] = 130100423122751,
	["file-text"] = 137500879695259,
	["fish"] = 111021382463121,
	["flag"] = 138855044839618,
	["flame"] = 100387296039230,
	["flask-conical"] = 136034291975821,
	["folder"] = 74468149216972,
	["folder-open"] = 113494038068082,
	["footprints"] = 103201682357056,
	["gamepad-2"] = 126074969556515,
	["gem"] = 119885288633197,
	["ghost"] = 106328952657518,
	["gift"] = 132134867818905,
	["globe"] = 92212450589588,
	["grid-3x3"] = 89460097852620,
	["hammer"] = 115289920652097,
	["hand"] = 89365086107053,
	["hash"] = 114460545628916,
	["heart"] = 86002618026030,
	["hexagon"] = 88140530555239,
	["hourglass"] = 104912162909967,
	["house"] = 76201794045889,
	["image"] = 95363568397236,
	["info"] = 126633647239092,
	["key"] = 78619442115317,
	["keyboard"] = 119681778821452,
	["layers"] = 79332487729164,
	["layout-grid"] = 98214291143480,
	["leaf"] = 139655802207519,
	["lightbulb"] = 139512613040907,
	["link"] = 91337265184176,
	["list"] = 74855969717709,
	["list-checks"] = 118587692416092,
	["lock"] = 94511696014400,
	["lock-open"] = 128126709887118,
	["log-out"] = 127867064657395,
	["mail"] = 115764997219328,
	["map"] = 127720087698836,
	["map-pin"] = 126788232088520,
	["maximize"] = 92485191441668,
	["medal"] = 91602036256176,
	["menu"] = 96553995054331,
	["message-square"] = 92352931885730,
	["minimize"] = 110869105682492,
	["minus"] = 94928568214894,
	["monitor"] = 93735049249369,
	["moon"] = 95605220866206,
	["mountain"] = 114300302118999,
	["move"] = 73317711159234,
	["package"] = 127438198290074,
	["palette"] = 105984703621000,
	["paperclip"] = 92969482157307,
	["pause"] = 102843309361702,
	["paw-print"] = 79059077917448,
	["pen"] = 138938001027671,
	["pencil"] = 99130927275468,
	["percent"] = 78193906698640,
	["pickaxe"] = 133350386368964,
	["pin"] = 78109602187276,
	["plane"] = 134159558852449,
	["play"] = 109039889229614,
	["plug"] = 119221521225617,
	["plus"] = 125345744382215,
	["power"] = 131204589299088,
	["rabbit"] = 121213289937806,
	["radar"] = 85583617626084,
	["radio"] = 103806019687604,
	["refresh-cw"] = 95894749312708,
	["repeat"] = 122955941776080,
	["rocket"] = 106868089574304,
	["rotate-cw"] = 96685576109168,
	["route"] = 123164379741812,
	["ruler"] = 80045876562573,
	["save"] = 112400162486605,
	["scissors"] = 96106454041019,
	["search"] = 91945241943601,
	["send"] = 89165624169656,
	["server"] = 137536208031314,
	["settings"] = 133220441796193,
	["share"] = 89333562969581,
	["shield"] = 129838924496395,
	["shopping-bag"] = 95775696224261,
	["shopping-cart"] = 127259338256299,
	["shrink"] = 80803757494361,
	["shuffle"] = 128461116448337,
	["skull"] = 138085898063966,
	["sliders-horizontal"] = 123876321379439,
	["smartphone"] = 133870842381885,
	["sparkles"] = 136365218255099,
	["sprout"] = 75388739294352,
	["square"] = 107410263353142,
	["star"] = 101421323940034,
	["store"] = 93780860756380,
	["sun"] = 140556911959904,
	["sword"] = 105666445812762,
	["swords"] = 101454174088778,
	["tag"] = 114719284818322,
	["target"] = 135691454830657,
	["tent"] = 74053747774277,
	["terminal"] = 126365458678145,
	["text-cursor-input"] = 83698332720549,
	["timer"] = 96981369974177,
	["toggle-left"] = 79894766189051,
	["toggle-right"] = 119121099775136,
	["tractor"] = 140349038560814,
	["trash"] = 140189920092418,
	["trash-2"] = 117439689014882,
	["tree-pine"] = 121402972915975,
	["triangle"] = 113045437221704,
	["triangle-alert"] = 124509031427373,
	["trophy"] = 98289898073039,
	["type"] = 100309040972104,
	["upload"] = 129663480759945,
	["user"] = 115081745706227,
	["users"] = 115802506829292,
	["wallet"] = 84143083304675,
	["waves"] = 107404960582027,
	["wheat"] = 111876932207712,
	["wifi"] = 116858464331400,
	["wind"] = 118479244779346,
	["wrench"] = 106930984915712,
	["x"] = 77236530693648,
	["zap"] = 124496590373771,
}
local ICON_ALIAS = {
	home = "house",
	["bar-chart"] = "chart-bar",
	sliders = "sliders-horizontal",
	["layout-dashboard"] = "layout-grid",
	["alert-triangle"] = "triangle-alert",
	aero = "aero-logo",
}
local function Icon(name)
	if type(name) == "number" then
		return "rbxassetid://" .. name
	end
	if type(name) == "string" then
		local s = name:gsub("^%s+", ""):gsub("%s+$", "")
		if s == "" then return "" end
		if s:find("rbxasset") or s:find("^https?://") then
			return s
		end
		if s:match("^%d+$") then
			return "rbxassetid://" .. s
		end
		name = s
	else
		name = ""
	end
	local id = BF_ICONS[name] or BF_ICONS[ICON_ALIAS[name] or ""] or ICONS[name]
	-- Custom Aero branding icon(s). This is an Image asset for ImageLabel.Image;
	-- the Decal asset cannot be used directly here.
	if not id and (name == "aero-logo" or name == "aero") then
		id = 90846874700488
	end
	return id and ("rbxassetid://" .. id) or ""
end

local WHITE = Color3.new(1, 1, 1)
local function Palette(c)
	local bright = (c.Accent.R * 0.299 + c.Accent.G * 0.587 + c.Accent.B * 0.114) > 0.6
	return {
		Background = c.Background,
		Panel = c.Panel,
		Element = c.Element,
		Hover = c.Hover,
		Outline = c.Outline,
		Accent = c.Accent,
		Accent2 = c.Accent2,
		Text = c.Text,
		DimText = c.DimText,
		Risky = c.Risky,
		Field = c.Element,
		Track = c.Element,
		Divider = c.Outline,
		TextBright = c.Text,
		SubText = c.DimText,
		Knob = c.Text,
		Danger = c.Risky,
		Check = bright and c.Background or WHITE,
	}
end

local rgb = Color3.fromRGB
local THEMES = {
	{
		"Mono",
		{ 10, 10, 10 },
		{ 16, 16, 16 },
		{ 24, 24, 24 },
		{ 32, 32, 32 },
		{ 42, 42, 42 },
		{ 235, 235, 235 },
		{ 235, 235, 235 },
		{ 240, 240, 240 },
		{ 140, 140, 140 },
		{ 255, 86, 86 },
	},
	{
		"Aero",
		{ 14, 11, 10 },
		{ 21, 17, 16 },
		{ 31, 25, 23 },
		{ 41, 33, 30 },
		{ 51, 41, 38 },
		{ 255, 122, 48 },
		{ 255, 209, 48 },
		{ 242, 236, 232 },
		{ 150, 138, 132 },
		{ 255, 86, 86 },
	},
	{
		"Blue",
		{ 11, 11, 14 },
		{ 17, 17, 21 },
		{ 25, 25, 31 },
		{ 33, 33, 41 },
		{ 40, 40, 49 },
		{ 66, 133, 255 },
		{ 78, 66, 255 },
		{ 236, 236, 240 },
		{ 138, 138, 150 },
		{ 255, 86, 86 },
	},
	{
		"Blush",
		{ 10, 10, 11 },
		{ 16, 16, 18 },
		{ 25, 25, 28 },
		{ 34, 34, 38 },
		{ 36, 36, 40 },
		{ 240, 166, 196 },
		{ 240, 167, 166 },
		{ 242, 238, 240 },
		{ 138, 134, 138 },
		{ 255, 86, 86 },
	},
	{
		"Crimson",
		{ 14, 10, 11 },
		{ 21, 15, 17 },
		{ 31, 22, 25 },
		{ 42, 30, 34 },
		{ 52, 37, 42 },
		{ 230, 70, 95 },
		{ 230, 112, 70 },
		{ 244, 234, 236 },
		{ 152, 132, 138 },
		{ 255, 150, 80 },
	},
	{
		"Ember",
		{ 12, 14, 12 },
		{ 17, 20, 17 },
		{ 26, 30, 26 },
		{ 35, 40, 35 },
		{ 44, 50, 44 },
		{ 255, 140, 0 },
		{ 255, 247, 0 },
		{ 240, 243, 238 },
		{ 140, 148, 138 },
		{ 255, 86, 86 },
	},
	{
		"Forest",
		{ 10, 13, 10 },
		{ 15, 20, 15 },
		{ 22, 30, 22 },
		{ 30, 40, 30 },
		{ 38, 50, 38 },
		{ 140, 210, 120 },
		{ 120, 210, 138 },
		{ 234, 242, 232 },
		{ 130, 150, 128 },
		{ 255, 86, 86 },
	},
	{
		"Lavender",
		{ 12, 11, 16 },
		{ 18, 17, 24 },
		{ 27, 25, 35 },
		{ 36, 33, 46 },
		{ 42, 39, 54 },
		{ 178, 150, 255 },
		{ 222, 150, 255 },
		{ 240, 236, 246 },
		{ 140, 134, 156 },
		{ 255, 86, 86 },
	},
	{
		"Lemon",
		{ 12, 12, 10 },
		{ 18, 18, 15 },
		{ 27, 27, 22 },
		{ 36, 36, 29 },
		{ 44, 44, 36 },
		{ 245, 222, 100 },
		{ 207, 245, 100 },
		{ 244, 242, 232 },
		{ 148, 146, 128 },
		{ 255, 86, 86 },
	},
	{
		"Midnight",
		{ 8, 9, 16 },
		{ 13, 15, 26 },
		{ 20, 23, 38 },
		{ 28, 32, 50 },
		{ 36, 40, 62 },
		{ 120, 140, 255 },
		{ 157, 120, 255 },
		{ 234, 236, 248 },
		{ 128, 134, 168 },
		{ 255, 86, 86 },
	},
	{
		"Mint",
		{ 10, 13, 12 },
		{ 16, 20, 19 },
		{ 23, 29, 27 },
		{ 31, 39, 36 },
		{ 38, 48, 45 },
		{ 64, 224, 160 },
		{ 64, 221, 224 },
		{ 232, 240, 236 },
		{ 132, 150, 142 },
		{ 255, 86, 86 },
	},
	{
		"Ocean",
		{ 9, 12, 15 },
		{ 14, 19, 24 },
		{ 21, 28, 35 },
		{ 28, 37, 46 },
		{ 34, 45, 56 },
		{ 72, 200, 230 },
		{ 72, 134, 230 },
		{ 232, 240, 246 },
		{ 128, 146, 160 },
		{ 255, 86, 86 },
	},
	{
		"Paper",
		{ 244, 244, 247 },
		{ 255, 255, 255 },
		{ 236, 236, 241 },
		{ 226, 226, 233 },
		{ 216, 216, 224 },
		{ 236, 110, 160 },
		{ 236, 113, 110 },
		{ 26, 26, 30 },
		{ 118, 118, 130 },
		{ 220, 60, 60 },
	},
	{
		"Peach",
		{ 14, 11, 10 },
		{ 21, 17, 15 },
		{ 31, 25, 22 },
		{ 41, 33, 29 },
		{ 51, 41, 36 },
		{ 255, 176, 140 },
		{ 255, 224, 140 },
		{ 244, 238, 232 },
		{ 152, 140, 130 },
		{ 255, 86, 86 },
	},
	{
		"Rose",
		{ 14, 10, 12 },
		{ 21, 16, 19 },
		{ 31, 23, 28 },
		{ 41, 31, 37 },
		{ 51, 38, 46 },
		{ 255, 92, 146 },
		{ 255, 106, 92 },
		{ 242, 232, 238 },
		{ 150, 132, 142 },
		{ 255, 86, 86 },
	},
}
local THEME_KEYS =
	{ "Background", "Panel", "Element", "Hover", "Outline", "Accent", "Accent2", "Text", "DimText", "Risky" }
Library.Presets, Library.PresetNames = {}, {}
for _, t in THEMES do
	local c = {}
	for i, key in THEME_KEYS do
		c[key] = rgb(t[i + 1][1], t[i + 1][2], t[i + 1][3])
	end
	Library.Presets[t[1]] = Palette(c)
	table.insert(Library.PresetNames, t[1])
end

Library.Refreshers = {}
function Library:OnThemeRefresh(fn)
	table.insert(self.Refreshers, fn)
end

function Library:ApplyTheme(theme)
	if type(theme) == "string" then
		self.ThemeName = theme
		theme = self.Presets[theme]
	end
	if not theme then
		return
	end
	for k, v in theme do
		self.Theme[k] = v
	end
	for obj, props in self.Registry do
		if obj.Parent then
			for prop, key in props do
				if self.Theme[key] then
					obj[prop] = self.Theme[key]
				end
			end
		else
			self.Registry[obj] = nil
		end
	end
	for _, fn in self.Refreshers do
		pcall(fn)
	end
	if self.ApplyGlow then
		self:ApplyGlow()
	end
	if self.OnThemeChanged then
		pcall(self.OnThemeChanged)
	end
end

function Library:SetThemeColor(key, color)
	self.Theme[key] = color
	local c = {}
	for _, k in THEME_KEYS do
		c[k] = self.Theme[k]
	end
	self:ApplyTheme(Palette(c))
end

function Library:SetAccent(color)
	self:SetThemeColor("Accent", color)
end
function Library:ApplyFullTheme()
	self:ApplyTheme(self.Theme)
end

Library:ApplyTheme("Mono")

local function GuiParent()
	local ok, h = pcall(function()
		return gethui and gethui()
	end)
	if ok and h then
		return h
	end
	local canCore = pcall(function()
		local probe = Instance.new("Folder")
		probe.Parent = CoreGui
		probe:Destroy()
	end)
	if canCore then
		return CoreGui
	end
	local pg = LocalPlayer
		and (LocalPlayer:FindFirstChildOfClass("PlayerGui") or LocalPlayer:WaitForChild("PlayerGui", 3))
	return pg or CoreGui
end

local function SafeFile(fn, ...)
	local ok, r = pcall(fn, ...)
	return ok and r or nil
end

local function LoadingScreen(title, version, parent)
	local gui = Create("ScreenGui", {
		Name = HttpService:GenerateGUID(false),
		IgnoreGuiInset = true,
		DisplayOrder = 99999,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		ResetOnSpawn = false,
		Parent = parent,
	})
	local card = Create("CanvasGroup", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.52),
		Size = UDim2.fromOffset(300, 116),
		GroupTransparency = 1,
		Theme = { BackgroundColor3 = "Panel" },
		Parent = gui,
	})
	Corner(card, 10)
	Label({
		Position = UDim2.fromOffset(16, 17),
		Size = UDim2.new(1, -78, 0, 18),
		Text = title or "Aero",
		FontFace = FONT.Bold,
		TextSize = 16,
		Theme = { TextColor3 = "TextBright" },
		Parent = card,
	})
	Label({
		Position = UDim2.fromOffset(16, 35),
		Size = UDim2.new(1, -78, 0, 14),
		Text = version or "",
		FontFace = FONT.Regular,
		TextSize = 12,
		Theme = { TextColor3 = "SubText" },
		Parent = card,
	})
	local track = Create("Frame", {
		Position = UDim2.new(0, 16, 1, -40),
		Size = UDim2.new(1, -32, 0, 4),
		Theme = { BackgroundColor3 = "Track" },
		Parent = card,
	})
	Corner(track, 2)
	local fill =
		Create("Frame", { Size = UDim2.fromScale(0, 1), Theme = { BackgroundColor3 = "Accent" }, Parent = track })
	Corner(fill, 2)
	local status = Label({
		Position = UDim2.new(0, 16, 1, -30),
		Size = UDim2.new(1, -32, 0, 16),
		Text = "Loading...",
		FontFace = FONT.Regular,
		TextSize = 12,
		Theme = { TextColor3 = "SubText" },
		Parent = card,
	})

	Tween(card, { GroupTransparency = 0, Position = UDim2.fromScale(0.5, 0.5) }, 0.35)
	local steps = { "Loading interface", "Loading settings", "Ready" }
	for i, s in steps do
		status.Text = s
		Tween(fill, { Size = UDim2.fromScale(i / #steps, 1) }, 0.3)
		task.wait(0.32)
	end
	Tween(card, { GroupTransparency = 1, Position = UDim2.fromScale(0.5, 0.48) }, 0.3)
	task.wait(0.3)
	gui:Destroy()
end

local Window = {}
Window.__index = Window

local SIDEBAR, TOPBAR = 156, 48

local function MaskName(name)
	return #name <= 2 and name or name:sub(1, 2) .. string.rep("*", #name - 2)
end

local function FormatLeft(sec)
	if not sec or sec == math.huge or sec <= 0 or sec > 3e8 then
		return "lifetime"
	end
	local d, h, m = math.floor(sec / 86400), math.floor(sec % 86400 / 3600), math.floor(sec % 3600 / 60)
	if d > 0 then
		return string.format("%dd %dh", d, h)
	end
	return string.format("%dh %dm", h, m)
end

function Library:CreateWindow(Config)
	Config = Config or {}
	if GENV._ZeroWindow then
		pcall(function()
			GENV._ZeroWindow:Unload()
		end)
	end
	self.Unloaded = false
	self.Started = os.clock()
	self.UnloadCallbacks = {}
	-- Reset config lifecycle state for the new window. Suppress autosave until
	-- autoload has applied saved values, otherwise building the UI (which writes
	-- default flags) would overwrite the user's config before it is loaded.
	self.LoadingConfig = false
	self.AutosavePending = false
	self.PendingConfig = nil
	self.LoadedConfig = nil
	self.AutoloadName = nil
	self.SuppressAutosave = true
	task.delay(20, function()
		if not self.Unloaded and self.SuppressAutosave then
			self.SuppressAutosave = false
		end
	end)
	table.clear(self.Options)
	table.clear(self.Flags)
	table.clear(self.Registry)
	table.clear(self.SearchIndex)
	if self.Buttons then
		table.clear(self.Buttons)
	else
		self.Buttons = {}
	end
	GENV._ZeroLibrary = self
	-- Resolve config folder (support ConfigFolder/Folder; keep scripts & UI in sync)
	local resolvedFolder = Config.Folder or Config.ConfigFolder or self.Folder or "Aero"
	Config.Folder = resolvedFolder
	self.Folder = resolvedFolder
	pcall(function()
		if makefolder and not isfolder(resolvedFolder) then
			makefolder(resolvedFolder)
		end
		if makefolder and not isfolder(resolvedFolder .. "/configs") then
			makefolder(resolvedFolder .. "/configs")
		end
	end)
	if not Config.GameName then
		pcall(function()
			Config.GameName = MarketplaceService:GetProductInfo(game.PlaceId).Name
		end)
	end
	if Config.ToggleKey then
		self.ToggleKey = Config.ToggleKey
	end

	local parent = GuiParent()
	if Config.LoadingScreen ~= false then
		LoadingScreen(Config.Title, Config.Version, parent)
	end

	local size = Config.Size or UDim2.fromOffset(780, 560)
	local W = setmetatable({ Categories = {}, Sections = {}, Tabs = {}, Visible = true, Config = Config }, Window)

	W.Gui = Create("ScreenGui", {
		Name = HttpService:GenerateGUID(false),
		IgnoreGuiInset = true,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		ResetOnSpawn = false,
		DisplayOrder = 9999,
		Parent = parent,
	})
	Library.Holder = W.Gui

	W.Main = Create("CanvasGroup", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = Config.Position or UDim2.fromScale(0.5, 0.5),
		Size = size,
		GroupTransparency = 1,
		Theme = { BackgroundColor3 = "Background" },
		Parent = W.Gui,
	})
	Corner(W.Main, 10)
	W.Scale = Create("UIScale", { Scale = 1, Parent = W.Main })
	pcall(function()
		local sh = Instance.new("UIShadow")
		sh.Color, sh.Transparency, sh.Spread, sh.Offset = Color3.new(0, 0, 0), 0.55, UDim2.new(), UDim2.new(0, 0, 0, 4)
		sh.Parent = W.Main
	end)
	W.WindowGradient = Create("UIGradient", { Enabled = false, Rotation = 45, Parent = W.Main })

	W.Shadow = Create("ImageLabel", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundTransparency = 1,
		Image = "rbxassetid://112971167999062",
		ImageColor3 = Color3.new(0, 0, 0),
		ImageTransparency = 1,
		ScaleType = Enum.ScaleType.Slice,
		SliceCenter = Rect.new(112, 112, 147, 147),
		SliceScale = 0.6,
		ZIndex = 0,
		Parent = W.Gui,
	})
	W.Glow = Create("ImageLabel", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundTransparency = 1,
		Image = "rbxassetid://112971167999062",
		ImageTransparency = 1,
		ScaleType = Enum.ScaleType.Slice,
		SliceCenter = Rect.new(112, 112, 147, 147),
		SliceScale = 0.6,
		ZIndex = 0,
		Theme = { ImageColor3 = "Accent" },
		Parent = W.Gui,
	})
	local function syncBack()
		local p, s = W.Main.Position, W.Main.AbsoluteSize
		W.Shadow.Position, W.Shadow.Size = p, UDim2.fromOffset(s.X + 60, s.Y + 60)
		W.Glow.Position, W.Glow.Size = p, UDim2.fromOffset(s.X + 50, s.Y + 50)
	end
	Connect(W.Main:GetPropertyChangedSignal("Position"), syncBack)
	Connect(W.Main:GetPropertyChangedSignal("AbsoluteSize"), syncBack)

	W.Sidebar =
		Create("Frame", { Size = UDim2.new(0, SIDEBAR, 1, 0), Theme = { BackgroundColor3 = "Panel" }, Parent = W.Main })
	Corner(W.Sidebar, 10)
	Create("Frame", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, 0),
		Size = UDim2.new(0, 12, 1, 0),
		BorderSizePixel = 0,
		Theme = { BackgroundColor3 = "Panel" },
		Parent = W.Sidebar,
	})

	local defaultLogo = Icon("aero-logo")
	local configuredIcon = (Config.Icon and tostring(Config.Icon) ~= "") and Icon(Config.Icon) or ""
	W.IconImage = Create("ImageLabel", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 10),
		Size = UDim2.fromOffset(44, 44),
		BackgroundTransparency = 1,
		ScaleType = Enum.ScaleType.Fit,
		Image = (configuredIcon ~= "" and configuredIcon) or defaultLogo,
		Parent = W.Sidebar,
	})
	Corner(W.IconImage, 8)

	W.TitleLabel = Label({
		Position = UDim2.fromOffset(0, 58),
		Size = UDim2.new(1, 0, 0, 20),
		Text = Config.Title or "Aero",
		FontFace = FONT.Bold,
		TextSize = 18,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Theme = { TextColor3 = "TextBright" },
		Parent = W.Sidebar,
	})
	W.VersionLabel = Label({
		Position = UDim2.fromOffset(0, 78),
		Size = UDim2.new(1, 0, 0, 14),
		Text = Config.Version or "",
		FontFace = FONT.Regular,
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Center,
		Theme = { TextColor3 = "SubText" },
		Parent = W.Sidebar,
	})

	W.Nav = Create("ScrollingFrame", {
		Position = UDim2.fromOffset(0, 100),
		Size = UDim2.new(1, 0, 1, -100 - 58),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 0,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		Parent = W.Sidebar,
	})
	List(W.Nav, 2)
	Pad(W.Nav, 0, 0, 4, 8)

	local card = Create("Frame", {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 0, 1, 0),
		Size = UDim2.new(1, 0, 0, 58),
		BackgroundTransparency = 1,
		Parent = W.Sidebar,
	})
	Create("Frame", {
		Position = UDim2.fromOffset(12, 0),
		Size = UDim2.new(1, -24, 0, 1),
		BorderSizePixel = 0,
		Theme = { BackgroundColor3 = "Divider" },
		Parent = card,
	})
	local avatar = Create("ImageLabel", {
		Position = UDim2.fromOffset(14, 14),
		Size = UDim2.fromOffset(30, 30),
		Theme = { BackgroundColor3 = "Element" },
		Parent = card,
	})
	Corner(avatar, 15)
	task.spawn(function()
		local ok, img = pcall(
			Players.GetUserThumbnailAsync,
			Players,
			LocalPlayer.UserId,
			Enum.ThumbnailType.HeadShot,
			Enum.ThumbnailSize.Size48x48
		)
		if ok then
			avatar.Image = img
		end
	end)
	Label({
		Position = UDim2.fromOffset(52, 21),
		Size = UDim2.new(1, -60, 0, 16),
		Text = MaskName(LocalPlayer.Name),
		FontFace = FONT.SemiBold,
		TextSize = 13,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = card,
	})

	W.Top = Create("Frame", {
		Position = UDim2.fromOffset(SIDEBAR, 0),
		Size = UDim2.new(1, -SIDEBAR, 0, TOPBAR),
		BackgroundTransparency = 1,
		Parent = W.Main,
	})
	W.Crumb = Label({
		Position = UDim2.fromOffset(14, 0),
		Size = UDim2.new(1, -160, 1, 0),
		RichText = true,
		Text = "",
		FontFace = FONT.Bold,
		TextSize = 14,
		Theme = { TextColor3 = "TextBright" },
		Parent = W.Top,
	})

	local search = Create("Frame", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -14, 0.5, 0),
		Size = UDim2.fromOffset(110, 30),
		Theme = { BackgroundColor3 = "Panel" },
		Parent = W.Top,
	})
	Corner(search, 8)
	local searchStroke =
		Create("UIStroke", { Thickness = 1, Transparency = 1, Theme = { Color = "Accent" }, Parent = search })
	Create("ImageLabel", {
		Position = UDim2.fromOffset(9, 8),
		Size = UDim2.fromOffset(14, 14),
		BackgroundTransparency = 1,
		Image = Icon("search"),
		Theme = { ImageColor3 = "SubText" },
		Parent = search,
	})
	W.SearchBox = Create("TextBox", {
		Position = UDim2.fromOffset(28, 0),
		Size = UDim2.new(1, -34, 1, 0),
		BackgroundTransparency = 1,
		Text = "",
		PlaceholderText = "search...",
		FontFace = FONT.Regular,
		TextSize = 13,
		TextXAlignment = Enum.TextXAlignment.Left,
		ClearTextOnFocus = false,
		Theme = { TextColor3 = "TextBright", PlaceholderColor3 = "SubText" },
		Parent = search,
	})
	Connect(W.SearchBox.Focused, function()
		Tween(searchStroke, { Transparency = 0.6 })
	end)
	Connect(W.SearchBox.FocusLost, function()
		Tween(searchStroke, { Transparency = 1 })
	end)

	W.Content = Create("Frame", {
		Position = UDim2.fromOffset(SIDEBAR, TOPBAR),
		Size = UDim2.new(1, -SIDEBAR, 1, -TOPBAR),
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		Parent = W.Main,
	})

	local grip = Create("TextButton", {
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -3, 1, -3),
		Size = UDim2.fromOffset(14, 14),
		BackgroundTransparency = 1,
		Text = "",
		ZIndex = 20,
		Parent = W.Main,
	})
	for i, len in { 8, 4 } do
		Create("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(10 - i * 2, 10 - i * 2),
			Size = UDim2.fromOffset(len, 1),
			Rotation = -45,
			BorderSizePixel = 0,
			Theme = { BackgroundColor3 = "SubText" },
			BackgroundTransparency = 0.4,
			Parent = grip,
		})
	end

	local dragging, resizing, start, startPos, startSize
	local function beginDrag(input)
		if
			input.UserInputType ~= Enum.UserInputType.MouseButton1
			and input.UserInputType ~= Enum.UserInputType.Touch
		then
			return
		end
		dragging, start, startPos = true, input.Position, W.Main.Position
		Tween(W.Main, { GroupTransparency = 0.12 }, 0.15)
	end
	Connect(W.Top.InputBegan, beginDrag)
	local dragZone = Create(
		"TextButton",
		{ Size = UDim2.new(1, 0, 0, 58), BackgroundTransparency = 1, Text = "", Parent = W.Sidebar }
	)
	Connect(dragZone.InputBegan, beginDrag)
	Connect(grip.InputBegan, function(input)
		if
			input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		then
			resizing, start, startSize = true, input.Position, W.Main.AbsoluteSize
		end
	end)
	Connect(UserInputService.InputChanged, function(input)
		if
			input.UserInputType ~= Enum.UserInputType.MouseMovement
			and input.UserInputType ~= Enum.UserInputType.Touch
		then
			return
		end
		local d = input.Position - (start or input.Position)
		if dragging then
			W.Main.Position =
				UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
		elseif resizing then
			W.Main.Size = UDim2.fromOffset(math.max(620, startSize.X + d.X), math.max(420, startSize.Y + d.Y))
		end
	end)
	Connect(UserInputService.InputEnded, function(input)
		if
			input.UserInputType ~= Enum.UserInputType.MouseButton1
			and input.UserInputType ~= Enum.UserInputType.Touch
		then
			return
		end
		if dragging then
			Tween(W.Main, { GroupTransparency = 0 }, 0.15)
		end
		dragging, resizing = false, false
	end)

	function W:SetVisible(state)
		if self.Visible == state and self.Main.Visible == state then
			return
		end
		self.Visible = state
		local home = self.HomePos or self.Main.Position
		if state then
			self.Main.Visible, self.Shadow.Visible, self.Glow.Visible = true, true, true
			self.Main.Position = UDim2.new(home.X.Scale, home.X.Offset, 1, self.Main.AbsoluteSize.Y)
			Tween(self.Main, { Position = home, GroupTransparency = 0 }, 0.45, Enum.EasingStyle.Quint)
			Tween(self.Shadow, { ImageTransparency = 0.45 }, 0.45)
			Tween(self.Glow, { ImageTransparency = Library.Glow.Window and 0.25 or 1 }, 0.45)
		else
			self.HomePos = self.Main.Position
			Tween(self.Main, {
				Position = UDim2.new(home.X.Scale, home.X.Offset, 1, self.Main.AbsoluteSize.Y),
				GroupTransparency = 1,
			}, 0.4, Enum.EasingStyle.Quint, Enum.EasingDirection.In)
			Tween(self.Shadow, { ImageTransparency = 1 }, 0.3)
			Tween(self.Glow, { ImageTransparency = 1 }, 0.3)
			task.delay(0.4, function()
				if not self.Visible then
					self.Main.Visible, self.Shadow.Visible, self.Glow.Visible = false, false, false
				end
			end)
			Library:ClosePopup()
		end
	end
	function W:ToggleVisible()
		local now = os.clock()
		if now - (self._LastToggle or 0) < 0.15 then
			return
		end
		self._LastToggle = now
		self:SetVisible(not self.Visible)
	end

	Connect(UserInputService.InputBegan, function(input, gpe)
		if gpe or Library.Binding then
			return
		end
		if input.KeyCode == Library.ToggleKey then
			W:ToggleVisible()
		end
	end)

	function W:SetScale(n)
		self.Scale.Scale = n
	end
	function W:SetDimBackground(on)
		if not self.Dim then
			self.Dim = Create("Frame", {
				Size = UDim2.fromScale(1, 1),
				BackgroundColor3 = Color3.new(0, 0, 0),
				BackgroundTransparency = 1,
				BorderSizePixel = 0,
				ZIndex = -1,
				Visible = false,
				Parent = self.Gui,
			})
		end
		self.Dim.Visible = on
		Tween(self.Dim, { BackgroundTransparency = on and 0.45 or 1 }, 0.2)
	end

	function W:SetMinimized(state)
		self.Minimized = state
		if state then
			self.FullSize = self.Main.Size
			Tween(self.Main, { Size = UDim2.fromOffset(self.Main.AbsoluteSize.X, TOPBAR) }, 0.25)
		else
			Tween(self.Main, { Size = self.FullSize or size }, 0.25)
		end
	end

	function W:SetExecutions(count)
		self.Executions = count
		self.VersionLabel.Text = (Config.Version or "") .. (count and ("  -  " .. count .. " runs") or "")
	end

	function W:Unload()
		Library.Unloaded = true
		for _, c in Library.Connections do
			pcall(function()
				c:Disconnect()
			end)
		end
		table.clear(Library.Connections)
		for _, fn in Library.UnloadCallbacks or {} do
			pcall(fn)
		end
		pcall(function()
			self.Gui:Destroy()
		end)
		pcall(function()
			if Library.NotifyGui then
				Library.NotifyGui:Destroy()
			end
		end)
		pcall(function()
			if Library.MobileGui then
				Library.MobileGui:Destroy()
				Library.MobileGui = nil
			end
		end)
		pcall(function()
			if Library.WatermarkGui then
				Library.WatermarkGui:Destroy()
				Library.WatermarkGui = nil
			end
		end)
		if GENV._ZeroWindow == self then
			GENV._ZeroWindow = nil
		end
	end

	GENV._ZeroWindow = W
	Library.Window = W

	task.defer(function()
		W.HomePos = W.Main.Position
		W.Visible = false
		W:SetVisible(true)
	end)
	return W
end

function Library:SetWatermark(on, title, gameName)
	if not on then
		if self.WatermarkGui then
			self.WatermarkGui.Enabled = false
		end
		return
	end
	if not self.WatermarkGui then
		self.WatermarkGui = Create("ScreenGui", {
			Name = HttpService:GenerateGUID(false),
			IgnoreGuiInset = true,
			DisplayOrder = 99996,
			ResetOnSpawn = false,
			Parent = GuiParent(),
		})
		local bar = Create("Frame", {
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, 0, 0, 14),
			Size = UDim2.fromOffset(0, 30),
			AutomaticSize = Enum.AutomaticSize.X,
			Theme = { BackgroundColor3 = "Panel" },
			Parent = self.WatermarkGui,
		})
		Corner(bar, 6)
		Pad(bar, 12, 12, 0, 0)
		List(bar, 10, Enum.FillDirection.Horizontal, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center)
		self.WatermarkBits = {}
		local order = 0
		local function bit(key, text, accent)
			if order > 0 then
				order += 1
				Create("Frame", {
					Size = UDim2.fromOffset(1, 14),
					BorderSizePixel = 0,
					LayoutOrder = order,
					Theme = { BackgroundColor3 = "Outline" },
					Parent = bar,
				})
			end
			order += 1
			self.WatermarkBits[key] = Label({
				Size = UDim2.fromOffset(0, 30),
				AutomaticSize = Enum.AutomaticSize.X,
				Text = text,
				FontFace = accent and FONT.Bold or FONT.Regular,
				TextSize = 14,
				LayoutOrder = order,
				Theme = { TextColor3 = accent and "Accent" or "DimText" },
				Parent = bar,
			})
		end
		bit("title", title or "Aero", true)
		bit("game", gameName or "")
		bit("fps", "0 fps")
		bit("ping", "0 ms")
		bit("clock", "00:00")
		task.spawn(function()
			while self.WatermarkGui and self.WatermarkGui.Parent do
				local fps = math.floor(1 / RunService.RenderStepped:Wait())
				local ping = 0
				pcall(function()
					ping = math.floor(StatsService.Network.ServerStatsItem["Data Ping"]:GetValue())
				end)
				self.WatermarkBits.fps.Text = fps .. " fps"
				self.WatermarkBits.ping.Text = ping .. " ms"
				self.WatermarkBits.clock.Text = os.date("%H:%M")
				task.wait(1)
			end
		end)
	end
	self.WatermarkGui.Enabled = true
end

function Library:SetMobileButton(on, W)
	if not on then
		if self.MobileGui then
			self.MobileGui.Enabled = false
		end
		return
	end
	if not self.MobileGui then
		self.MobileGui = Create("ScreenGui", {
			Name = HttpService:GenerateGUID(false),
			IgnoreGuiInset = true,
			DisplayOrder = 99995,
			ResetOnSpawn = false,
			Parent = GuiParent(),
		})
		local btn = Create("TextButton", {
			Position = UDim2.fromOffset(16, 120),
			Size = UDim2.fromOffset(44, 44),
			AutoButtonColor = false,
			Text = "",
			Theme = { BackgroundColor3 = "Panel" },
			Parent = self.MobileGui,
		})
		Corner(btn, 12)
		Create("ImageLabel", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(22, 22),
			BackgroundTransparency = 1,
			Image = Icon("layout-grid"),
			Theme = { ImageColor3 = "Accent" },
			Parent = btn,
		})
		local dragging, start, startPos, moved
		Connect(btn.InputBegan, function(i)
			if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
				dragging, moved, start, startPos = true, false, i.Position, btn.Position
			end
		end)
		Connect(UserInputService.InputChanged, function(i)
			if
				dragging
				and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch)
			then
				local d = i.Position - start
				if math.abs(d.X) + math.abs(d.Y) > 5 then
					moved = true
				end
				btn.Position = UDim2.fromOffset(startPos.X.Offset + d.X, startPos.Y.Offset + d.Y)
			end
		end)
		Connect(UserInputService.InputEnded, function(i)
			if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
				if dragging and not moved then
					W:ToggleVisible()
				end
				dragging = false
			end
		end)
	end
	self.MobileGui.Enabled = true
end

local WEATHER = {
	Snow = { Count = { 70, 35 }, Time = { 7, 16 } },
	Rain = { Count = { 90, 45 }, Time = { 0.45, 0.75 } },
	Petals = { Count = { 50, 26 }, Time = { 8, 15 }, Drift = 0.18, Spin = 360, Tint = true },
	Hearts = {
		Count = { 36, 18 },
		Time = { 7, 12 },
		Drift = 0.08,
		Icon = "heart",
		Size = { 10, 18 },
		Rise = true,
		Tint = true,
	},
	Stars = {
		Count = { 44, 22 },
		Time = { 12, 20 },
		Drift = 0.04,
		Icon = "star",
		Size = { 7, 13 },
		Twinkle = true,
		Tint = true,
	},
	Leaves = {
		Count = { 36, 18 },
		Time = { 7, 13 },
		Drift = 0.22,
		Icon = "leaf",
		Size = { 10, 16 },
		Spin = 300,
		Tint = true,
	},
}
Library.WeatherKinds = { "Off", "Snow", "Rain", "Petals", "Hearts", "Stars", "Leaves" }
Library.WeatherCfg = { Kind = "Off", Area = "Inside UI", Amount = 1, Size = 1 }

function Library:SetWeather(cfg)
	for k, v in cfg do
		self.WeatherCfg[k] = v
	end
	local c, W = self.WeatherCfg, self.Window
	if self.WeatherLayer then
		self.WeatherLayer:Destroy()
		self.WeatherLayer = nil
	end
	self.WeatherRun = (self.WeatherRun or 0) + 1
	local def = WEATHER[c.Kind]
	if not def or not W then
		return
	end
	local inside = c.Area == "Inside UI"
	local layer = Create("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		ZIndex = 40,
		Parent = inside and W.Main or W.Gui,
	})
	self.WeatherLayer = layer
	local run = self.WeatherRun
	local count = math.max(1, math.floor(def.Count[inside and 2 or 1] * c.Amount))

	local function spawnOne(first)
		if self.WeatherRun ~= run or not layer.Parent then
			return
		end
		local t = Library.Theme
		local lo, hi = (def.Size or { 3, 6 })[1], (def.Size or { 3, 6 })[2]
		local size = (lo + math.random() * (hi - lo)) * c.Size
		local k = (size / c.Size - lo) / math.max(hi - lo, 1)
		local alpha = 0.5 - k * 0.32
		local colour = def.Tint and t.Accent:Lerp(t.Accent2, math.random()):Lerp(WHITE, 0.25 + (1 - k) * 0.2) or t.Text
		local piece
		if def.Icon then
			piece = Create("ImageLabel", {
				Size = UDim2.fromOffset(size, size),
				BackgroundTransparency = 1,
				Image = Icon(def.Icon),
				ImageColor3 = colour,
				ImageTransparency = alpha,
				ZIndex = 41,
				Parent = layer,
			})
		elseif c.Kind == "Rain" then
			piece = Create("Frame", {
				Size = UDim2.fromOffset(1.5 * c.Size, 14 * c.Size),
				BorderSizePixel = 0,
				BackgroundColor3 = colour,
				BackgroundTransparency = 0.55,
				Rotation = 12,
				ZIndex = 41,
				Parent = layer,
			})
		else
			local w = c.Kind == "Petals" and size * 1.6 or size
			piece = Create("Frame", {
				Size = UDim2.fromOffset(w, size),
				BorderSizePixel = 0,
				BackgroundColor3 = colour,
				BackgroundTransparency = c.Kind == "Snow" and 0.25 or alpha,
				ZIndex = 41,
				Parent = layer,
			})
			Corner(piece, 99)
		end
		piece.AnchorPoint = Vector2.new(0.5, 0.5)
		piece.Rotation = def.Spin and math.random(0, 360) or (def.Icon and math.random(-20, 25) or piece.Rotation)
		local x = math.random()
		local from, to = def.Rise and 1.05 or -0.05, def.Rise and -0.05 or 1.05
		if first then
			from = math.random()
		end
		local life = def.Time[1] + math.random() * (def.Time[2] - def.Time[1])
		if first then
			life *= math.abs(to - from) / 1.1
		end
		piece.Position = UDim2.fromScale(x, from)
		local drift = (def.Drift or 0.02) * (math.random() < 0.5 and -1 or 1)
		Tween(piece, { Position = UDim2.fromScale(x + drift, to) }, life, Enum.EasingStyle.Linear)
		if def.Spin then
			Tween(
				piece,
				{ Rotation = piece.Rotation + def.Spin * (math.random() < 0.5 and -1 or 1) },
				life,
				Enum.EasingStyle.Linear
			)
		end
		if def.Twinkle then
			task.spawn(function()
				while piece.Parent do
					Tween(piece, { ImageTransparency = math.min(alpha + 0.4, 0.95) }, 0.8, Enum.EasingStyle.Sine)
					task.wait(0.8)
					if not piece.Parent then
						break
					end
					Tween(piece, { ImageTransparency = alpha }, 0.8, Enum.EasingStyle.Sine)
					task.wait(0.8)
				end
			end)
		end
		task.delay(life, function()
			if piece.Parent then
				piece:Destroy()
			end
			spawnOne(false)
		end)
	end
	for _ = 1, count do
		spawnOne(true)
	end
end

function Library:SetWallpaper(url, dim)
	local W = self.Window
	if not W then
		return
	end
	if url == false then
		if W.Wallpaper then
			W.Wallpaper:Destroy()
			W.Wallpaper = nil
		end
		return
	end
	if url and url ~= "" then
		if not W.Wallpaper then
			W.Wallpaper = Create("ImageLabel", {
				Size = UDim2.fromScale(1, 1),
				BackgroundTransparency = 1,
				ScaleType = Enum.ScaleType.Crop,
				ZIndex = 0,
				Parent = W.Main,
			})
			Corner(W.Wallpaper, 10)
			W.WallDim = Create("Frame", {
				Size = UDim2.fromScale(1, 1),
				BorderSizePixel = 0,
				ZIndex = 0,
				Theme = { BackgroundColor3 = "Background" },
				Parent = W.Wallpaper,
			})
			Corner(W.WallDim, 10)
		end
		W.Wallpaper.Image = url:match("^%d+$") and ("rbxassetid://" .. url) or url
	end
	if W.WallDim and dim then
		W.WallDim.BackgroundTransparency = 1 - dim
	end
end

function Library:SetIcon(url)
	local W = self.Window
	if not W then
		return
	end
	local resolved = Icon(url)
	if resolved == "" then
		-- keep default Aero icon/layout when cleared (same resolver tabs use)
		local cfgIcon = (W.Config and Icon(W.Config.Icon)) or ""
		resolved = (cfgIcon ~= "" and cfgIcon) or Icon("aero-logo")
	end
	if not W.IconImage then
		W.IconImage = Create("ImageLabel", {
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, 0, 0, 10),
			Size = UDim2.fromOffset(44, 44),
			BackgroundTransparency = 1,
			ScaleType = Enum.ScaleType.Fit,
			Parent = W.Sidebar,
		})
		Corner(W.IconImage, 8)
	end
	W.IconImage.Image = resolved
	-- fixed layout: icon above, title below (centered)
	W.IconImage.AnchorPoint = Vector2.new(0.5, 0)
	W.IconImage.Position = UDim2.new(0.5, 0, 0, 10)
	W.TitleLabel.Position = UDim2.fromOffset(0, 58)
	W.TitleLabel.Size = UDim2.new(1, 0, 0, 20)
	W.TitleLabel.TextXAlignment = Enum.TextXAlignment.Center
	W.VersionLabel.Position = UDim2.fromOffset(0, 78)
	W.VersionLabel.Size = UDim2.new(1, 0, 0, 14)
	W.VersionLabel.TextXAlignment = Enum.TextXAlignment.Center
end

Library.PatternCfg = { Kind = "None", Strength = 12 }
function Library:SetPattern(kind, strength)
	local c, W = self.PatternCfg, self.Window
	if kind then
		c.Kind = kind
	end
	if strength then
		c.Strength = strength
	end
	if not W then
		return
	end
	if W.Pattern then
		W.Pattern:Destroy()
		W.Pattern = nil
	end
	if c.Kind == "None" then
		return
	end
	local layer = Create("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		ZIndex = 0,
		Parent = W.Main,
	})
	W.Pattern = layer
	local a, step = 1 - c.Strength / 100 * 0.6, 24
	local size = W.Main.AbsoluteSize
	if c.Kind == "Diagonal" then
		for x = -size.Y, size.X, step do
			Create("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromOffset(x + size.Y / 2, size.Y / 2),
				Size = UDim2.fromOffset(1, size.Y * 1.5),
				Rotation = 45,
				BorderSizePixel = 0,
				BackgroundTransparency = a,
				Theme = { BackgroundColor3 = "Outline" },
				Parent = layer,
			})
		end
		return
	elseif c.Kind == "Noise" then
		for _ = 1, math.floor(size.X * size.Y / 900) do
			Create("Frame", {
				Position = UDim2.fromOffset(math.random(0, size.X), math.random(0, size.Y)),
				Size = UDim2.fromOffset(1, 1),
				BorderSizePixel = 0,
				BackgroundTransparency = a,
				Theme = { BackgroundColor3 = "Text" },
				Parent = layer,
			})
		end
		return
	end
	if c.Kind == "Grid" then
		for x = 0, size.X, step do
			Create("Frame", {
				Position = UDim2.fromOffset(x, 0),
				Size = UDim2.new(0, 1, 1, 0),
				BorderSizePixel = 0,
				BackgroundTransparency = a,
				Theme = { BackgroundColor3 = "Divider" },
				Parent = layer,
			})
		end
		for y = 0, size.Y, step do
			Create("Frame", {
				Position = UDim2.fromOffset(0, y),
				Size = UDim2.new(1, 0, 0, 1),
				BorderSizePixel = 0,
				BackgroundTransparency = a,
				Theme = { BackgroundColor3 = "Divider" },
				Parent = layer,
			})
		end
	else
		for x = step / 2, size.X, step do
			for y = step / 2, size.Y, step do
				local dot = Create("Frame", {
					Position = UDim2.fromOffset(x, y),
					Size = UDim2.fromOffset(2, 2),
					BorderSizePixel = 0,
					BackgroundTransparency = a,
					Theme = { BackgroundColor3 = "Divider" },
					Parent = layer,
				})
				Corner(dot, 1)
			end
		end
	end
end

Library.UserThemeFile = "Aero/themes.json"
local function readThemes()
	local raw = SafeFile(readfile, Library.UserThemeFile)
	local ok, t = pcall(function()
		return HttpService:JSONDecode(raw)
	end)
	return ok and type(t) == "table" and t or {}
end
local function packTheme(theme)
	local out = {}
	for k, v in theme do
		if typeof(v) == "Color3" then
			out[k] = { v.R, v.G, v.B }
		end
	end
	return out
end
function Library:SaveUserTheme(name)
	local all = readThemes()
	all[name] = packTheme(self.Theme)
	pcall(writefile, self.UserThemeFile, HttpService:JSONEncode(all))
	self:LoadUserThemes()
end
function Library:DeleteUserTheme(name)
	local all = readThemes()
	if not all[name] then
		return false
	end
	all[name] = nil
	pcall(writefile, self.UserThemeFile, HttpService:JSONEncode(all))
	self.Presets[name] = nil
	local i = table.find(self.PresetNames, name)
	if i then
		table.remove(self.PresetNames, i)
	end
	return true
end
function Library:LoadUserThemes()
	for name, packed in readThemes() do
		local t = {}
		for k, v in packed do
			t[k] = Color3.new(v[1], v[2], v[3])
		end
		self.Presets[name] = t
		if not table.find(self.PresetNames, name) then
			table.insert(self.PresetNames, name)
		end
	end
end
Library:LoadUserThemes()

function Library:OnUnload(fn)
	self.UnloadCallbacks = self.UnloadCallbacks or {}
	table.insert(self.UnloadCallbacks, fn)
end
function Library:Unload()
	if self.Window then
		self.Window:Unload()
	end
end

local Category = {}
Category.__index = Category
local Tab = {}
Tab.__index = Tab

local NAV_ICONS = {
	["main menu"] = "layout-grid",
	["main"] = "swords",
	["home"] = "home",
	["farm"] = "swords",
	["bosses"] = "crown",
	["world bosses"] = "crown",
	["combat"] = "sword",
	["survival"] = "shield",
	["player"] = "user",
	["character"] = "user",
	["identity"] = "user",
	["movement"] = "move",
	["visuals"] = "eye",
	["esp"] = "eye",
	["camera"] = "eye",
	["world"] = "compass",
	["navigation"] = "map",
	["teleports"] = "map",
	["travel"] = "map",
	["server"] = "server",
	["events"] = "calendar",
	["halloween"] = "ghost",
	["fishing"] = "fish",
	["selling"] = "coins",
	["trade"] = "coins",
	["race"] = "rocket",
	["fish + horse"] = "fish",
	["dungeon"] = "swords",
	["trainer"] = "crown",
	["schematics"] = "layout-dashboard",
	["weapons"] = "sword",
	["priority"] = "sliders",
	["roll"] = "shuffle",
	["rolls"] = "shuffle",
	["reroll"] = "refresh-cw",
	["progression"] = "bar-chart",
	["tower"] = "layout-dashboard",
	["inventory"] = "package",
	["misc"] = "wrench",
	["utilities"] = "wrench",
	["webhook"] = "bell",
	["chat & logs"] = "bell",
	["stats"] = "bar-chart",
	["settings"] = "settings",
	["aimbot"] = "crosshair",
	["silent aim"] = "eye",
	["crosshairs"] = "crosshair",
	["skins"] = "user",
}
local function NavIcon(name)
	return NAV_ICONS[(name or ""):lower()] or "layout-dashboard"
end

function Window:AddCategory(Name)
	local C = setmetatable(
		{ Window = self, Name = Name, Tabs = {}, Rows = {}, Order = #self.Categories * 1000, Collapsed = false },
		Category
	)

	local head = Create("TextButton", {
		Size = UDim2.new(1, 0, 0, 26),
		BackgroundTransparency = 1,
		AutoButtonColor = false,
		Text = "",
		LayoutOrder = C.Order,
		Parent = self.Nav,
	})
	Label({
		Position = UDim2.fromOffset(14, 0),
		Size = UDim2.new(1, -40, 1, 0),
		Text = Name,
		FontFace = FONT.Medium,
		TextSize = 12,
		Theme = { TextColor3 = "SubText" },
		Parent = head,
	})
	local chev = Create("ImageLabel", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -12, 0.5, 0),
		Size = UDim2.fromOffset(14, 14),
		BackgroundTransparency = 1,
		Image = Icon("chevron-down"),
		Theme = { ImageColor3 = "SubText" },
		Parent = head,
	})
	C.Header, C.Chevron = head, chev

	function C:SetCollapsed(state)
		self.Collapsed = state
		for _, T in self.Tabs do
			T:RefreshRows()
		end
		Tween(chev, { Rotation = state and -90 or 0 }, 0.18)
	end
	Connect(head.MouseButton1Click, function()
		C:SetCollapsed(not C.Collapsed)
	end)

	table.insert(self.Categories, C)
	return C
end

local function BuildTab(W, C, Name, iconOverride, order, indent, height)
	local row = Create("TextButton", {
		Size = UDim2.new(1, 0, 0, height),
		BackgroundTransparency = 1,
		AutoButtonColor = false,
		Text = "",
		LayoutOrder = order,
		Parent = W.Nav,
	})
	local pill = Create("Frame", {
		Position = UDim2.fromOffset(6 + indent, 1),
		Size = UDim2.new(1, -12 - indent, 1, -2),
		BackgroundTransparency = 1,
		Theme = { BackgroundColor3 = "Element" },
		Parent = row,
	})
	Corner(pill, 7)
	local bar = Create("Frame", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.fromScale(0, 0.5),
		Size = UDim2.fromOffset(3, 0),
		BackgroundTransparency = 1,
		Theme = { BackgroundColor3 = "Accent" },
		Parent = row,
	})
	Corner(bar, 2)
	local barGlow = Library:AddGlow(bar, 0.6)
	local icon = Create("ImageLabel", {
		Position = UDim2.fromOffset(13 + indent, (height - 16) / 2),
		Size = UDim2.fromOffset(16, 16),
		BackgroundTransparency = 1,
		Image = Icon(iconOverride or NavIcon(Name)),
		Theme = { ImageColor3 = "SubText" },
		Parent = row,
	})
	local text = Label({
		Position = UDim2.fromOffset(37 + indent, 0),
		Size = UDim2.new(1, -45 - indent, 1, 0),
		Text = Name,
		FontFace = FONT.Medium,
		TextSize = 14,
		Theme = { TextColor3 = "SubText" },
		Parent = row,
	})

	local page = Create("ScrollingFrame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Visible = false,
		ScrollBarThickness = 3,
		ScrollBarImageColor3 = Color3.fromRGB(60, 60, 70),
		ScrollBarImageTransparency = 0.4,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		Parent = W.Content,
	})
	Pad(page, 0, 0, 0, 14)
	local cols = Create("Frame", {
		Position = UDim2.fromOffset(14, 14),
		Size = UDim2.new(1, -32, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Parent = page,
	})
	List(cols, 12, Enum.FillDirection.Horizontal)
	local left = Create("Frame", {
		Size = UDim2.new(0.5, -6, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		LayoutOrder = 1,
		Parent = cols,
	})
	local right = Create("Frame", {
		Size = UDim2.new(0.5, -6, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		LayoutOrder = 2,
		Parent = cols,
	})
	List(left, 12)
	List(right, 12)

	local T = setmetatable({
		Window = W,
		Category = C,
		Name = Name,
		Page = page,
		Row = row,
		Bar = bar,
		Icon = icon,
		Text = text,
		Pill = pill,
		BarGlow = barGlow,
		Columns = { left, right },
		GroupCount = 0,
		Groupboxes = {},
		Subs = {},
		Expanded = true,
		Order = order,
	}, Tab)
	table.insert(C.Rows, row)
	table.insert(W.Tabs, T)

	Connect(row.MouseEnter, function()
		if W.ActiveTab ~= T then
			pill.BackgroundColor3 = Library.Theme.Element
			Tween(pill, { BackgroundTransparency = 0.5 })
		end
	end)
	Connect(row.MouseLeave, function()
		if W.ActiveTab ~= T then
			Tween(pill, { BackgroundTransparency = 1 })
		end
	end)
	Connect(row.MouseButton1Click, function()
		if #T.Subs > 0 then
			T.Expanded = not T.Expanded
			T:RefreshRows()
			if T.Expanded and not (W.ActiveTab and W.ActiveTab.Parent == T) then
				T.Subs[1]:Select()
			end
		else
			T:Select()
		end
	end)
	return T
end

Library:OnThemeRefresh(function()
	local W = Library.Window
	local T = W and W.ActiveTab
	if not T then
		return
	end
	T.Icon.ImageColor3, T.Text.TextColor3, T.Pill.BackgroundColor3 =
		Library.Theme.Accent, Library.Theme.TextBright, Library.Theme.Element
	if T.Parent then
		T.Parent.Icon.ImageColor3, T.Parent.Text.TextColor3 = Library.Theme.Accent, Library.Theme.TextBright
	end
	for _, other in W.Tabs do
		if other ~= T and other ~= T.Parent then
			other.Icon.ImageColor3, other.Text.TextColor3 = Library.Theme.SubText, Library.Theme.SubText
		end
	end
end)

function Category:AddTab(Name, iconOverride)
	local W = self.Window
	local T = BuildTab(W, self, Name, iconOverride, self.Order + (#self.Tabs + 1) * 20, 0, 34)
	table.insert(self.Tabs, T)
	if not W.ActiveTab then
		T:Select()
	end
	return T
end

function Tab:AddSubTab(Name, iconOverride)
	local W, C = self.Window, self.Category
	local S = BuildTab(W, C, Name, iconOverride, self.Order + #self.Subs + 1, 14, 30)
	S.Parent = self
	table.insert(self.Subs, S)
	S.Row.Visible = self.Expanded and not C.Collapsed
	if W.ActiveTab == self then
		S:Select()
	end
	return S
end

function Tab:RefreshRows()
	local hidden = self.Category.Collapsed
	self.Row.Visible = not hidden
	for _, S in self.Subs do
		S.Row.Visible = not hidden and self.Expanded
	end
end

function Tab:Select()
	local W = self.Window
	if W.ActiveTab == self then
		return
	end
	if #self.Subs > 0 then
		return self.Subs[1]:Select()
	end
	if W.ActiveTab then
		local old = W.ActiveTab
		if old.Parent and old.Parent ~= self.Parent then
			old.Parent.Icon.ImageColor3 = Library.Theme.SubText
			old.Parent.Text.TextColor3 = Library.Theme.SubText
			old.Parent.Text.FontFace = FONT.Medium
		end
		old.Page.Visible = false
		old.Bar.Size, old.Bar.BackgroundTransparency = UDim2.fromOffset(3, 0), 1
		Library:SetGlow(old.BarGlow, false)
		old.Pill.BackgroundTransparency = 1
		old.Icon.ImageColor3 = Library.Theme.SubText
		old.Text.TextColor3 = Library.Theme.SubText
		old.Text.FontFace = FONT.Medium
	end
	W.ActiveTab = self
	self.Page.Visible = true
	self.Pill.BackgroundColor3 = Library.Theme.Element
	self.Pill.BackgroundTransparency = 0
	self.Bar.Size, self.Bar.BackgroundTransparency = UDim2.fromOffset(3, 26), 0
	task.delay(0.15, function()
		if W.ActiveTab == self then
			Ease(self.Bar, { Size = UDim2.fromOffset(3, 18) }, "Bar")
		end
	end)
	self.Page.Position = UDim2.fromOffset(0, 2)
	Ease(self.Page, { Position = UDim2.fromOffset(0, 0) }, "Nudge")
	Library:SetGlow(self.BarGlow, true)
	self.Icon.ImageColor3 = Library.Theme.Accent
	self.Text.TextColor3 = Library.Theme.TextBright
	self.Text.FontFace = FONT.SemiBold
	self.Text.TextColor3 = Library.Theme.TextBright

	if self.Parent then
		self.Parent.Icon.ImageColor3 = Library.Theme.Accent
		self.Parent.Text.TextColor3 = Library.Theme.TextBright
		self.Parent.Text.FontFace = FONT.SemiBold
	end
	local a = Library.Theme.Accent
	W.Crumb.Text = string.format(
		'<font color="rgb(%d,%d,%d)">%s</font>  >  %s',
		a.R * 255,
		a.G * 255,
		a.B * 255,
		self.Parent and self.Parent.Name or self.Category.Name,
		self.Name
	)
end

function Tab:NextColumn()
	local l, r = self.Columns[1].AbsoluteSize.Y, self.Columns[2].AbsoluteSize.Y
	return (l <= r) and self.Columns[1] or self.Columns[2]
end

function Library:HookSearch(W)
	Connect(W.SearchBox:GetPropertyChangedSignal("Text"), function()
		local q = W.SearchBox.Text:lower()
		for _, T in W.Tabs do
			local hit = q == "" or T.Name:lower():find(q, 1, true) ~= nil
			for _, gb in T.Groupboxes do
				for _, entry in gb.Entries or {} do
					local match = q == "" or (entry.Text and entry.Text:lower():find(q, 1, true))
					entry.Holder.Visible = match and true or false
				end
			end
			T.Row.Visible = (q == "" or hit or T.AnyMatch)
		end
	end)
end

local Groupbox = {}
Groupbox.__index = Groupbox

local GROUP_ICONS = {
	["movement"] = "move",
	["black marketer"] = "store",
	["auto trade"] = "coins",
	["status"] = "clock",
	["stats"] = "bar-chart",
	["account"] = "key",
	["quick actions"] = "zap",
	["theme"] = "palette",
	["configs"] = "folder",
	["menu"] = "sliders",
	["webhook"] = "bell",
	["webhook events"] = "bell",
	["juzo"] = "crown",
	["juzo fight"] = "sword",
	["mob farm"] = "swords",
}
local function GroupIcon(name)
	return GROUP_ICONS[(name or ""):lower()] or "layout-dashboard"
end

Library.LayoutFile = "Aero/layout.json"
local function ReadLayout()
	local data = SafeFile(readfile, Library.LayoutFile)
	if not data then
		return {}
	end
	local ok, t = pcall(HttpService.JSONDecode, HttpService, data)
	return ok and t or {}
end
local function SaveLayout(t)
	pcall(writefile, Library.LayoutFile, HttpService:JSONEncode(t))
end

local function ReadCollapse()
	local data = SafeFile(readfile, Library.CollapseFile)
	if not data then
		return {}
	end
	local ok, t = pcall(HttpService.JSONDecode, HttpService, data)
	return ok and t or {}
end
local function SaveCollapse(state)
	pcall(writefile, Library.CollapseFile, HttpService:JSONEncode(state))
end

local function MakeCardMovable(G, head, chevron)
	local Tab, W = G.Tab, G.Window
	local key = Tab.Name .. "::" .. G.Name

	local function saveSpot()
		local col = table.find(Tab.Columns, G.Card.Parent)
		if not col then
			return
		end
		local layout = ReadLayout()
		layout[key] = { col = col, order = G.Card.LayoutOrder }
		SaveLayout(layout)
	end
	G.SaveSpot = saveSpot

	local popped
	function G:PopOut()
		if popped then
			return
		end
		local home, order = self.Card.Parent, self.Card.LayoutOrder
		popped = { home = home, order = order }
		local w = self.Card.AbsoluteSize.X
		local float = Create("Frame", {
			Position = UDim2.fromOffset(self.Card.AbsolutePosition.X, self.Card.AbsolutePosition.Y),
			Size = UDim2.fromOffset(w, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			ZIndex = 50,
			Theme = { BackgroundColor3 = "Panel" },
			Parent = W.Gui,
		})
		Corner(float, 8)
		Create("UIStroke", { Thickness = 1, Transparency = 0.4, Theme = { Color = "Outline" }, Parent = float })
		local bar = Create("TextButton", {
			Size = UDim2.new(1, 0, 0, 36),
			BackgroundTransparency = 1,
			AutoButtonColor = false,
			Text = "",
			ZIndex = 51,
			Parent = float,
		})
		Label({
			Position = UDim2.fromOffset(14, 0),
			Size = UDim2.new(1, -70, 1, 0),
			Text = self.Name,
			FontFace = FONT.SemiBold,
			TextSize = 15,
			ZIndex = 51,
			Theme = { TextColor3 = "TextBright" },
			Parent = bar,
		})
		local close = Create("TextButton", {
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -34, 0.5, 0),
			Size = UDim2.fromOffset(18, 18),
			BackgroundTransparency = 1,
			Text = "",
			ZIndex = 51,
			Parent = bar,
		})
		Create("ImageLabel", {
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Image = Icon("x"),
			ZIndex = 51,
			Theme = { ImageColor3 = "SubText" },
			Parent = close,
		})
		local shrink = Create("TextButton", {
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -12, 0.5, 0),
			Size = UDim2.fromOffset(18, 18),
			BackgroundTransparency = 1,
			Text = "",
			ZIndex = 51,
			Parent = bar,
		})
		local shrinkIcon = Create("ImageLabel", {
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Image = Icon("chevron-down"),
			ZIndex = 51,
			Theme = { ImageColor3 = "SubText" },
			Parent = shrink,
		})

		local hold = Create("Frame", {
			Position = UDim2.fromOffset(0, 36),
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			Parent = float,
		})
		self.Card.Parent = hold
		self.Card.Size = UDim2.new(1, 0, 0, 0)
		self.Card.BackgroundTransparency = 1
		head.Visible = false

		Connect(shrink.MouseButton1Click, function()
			self.Body.Visible = not self.Body.Visible
			Tween(shrinkIcon, { Rotation = self.Body.Visible and 0 or -90 }, 0.18)
		end)
		Connect(close.MouseButton1Click, function()
			self.Card.Parent = popped.home
			self.Card.LayoutOrder = popped.order
			self.Card.BackgroundTransparency = 0
			head.Visible = true
			self.Body.Visible = not self.Collapsed
			float:Destroy()
			popped = nil
		end)

		local dragging, start, startPos
		Connect(bar.InputBegan, function(i)
			if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
				dragging, start, startPos = true, i.Position, float.Position
			end
		end)
		Connect(UserInputService.InputChanged, function(i)
			if
				dragging
				and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch)
			then
				local d = i.Position - start
				float.Position = UDim2.fromOffset(startPos.X.Offset + d.X, startPos.Y.Offset + d.Y)
			end
		end)
		Connect(UserInputService.InputEnded, function(i)
			if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
				dragging = false
			end
		end)
	end

	local dragging, moved, start, ghostHome, placeholder
	local function cards(col)
		local out = {}
		for _, c in col:GetChildren() do
			if c:IsA("Frame") and c ~= placeholder then
				table.insert(out, c)
			end
		end
		table.sort(out, function(a, b)
			return a.LayoutOrder < b.LayoutOrder
		end)
		return out
	end
	local function drop(x, y)
		local col = Tab.Columns[1]
		for _, c in Tab.Columns do
			if x >= c.AbsolutePosition.X and x <= c.AbsolutePosition.X + c.AbsoluteSize.X then
				col = c
				break
			end
		end
		local order = 1
		for _, c in cards(col) do
			if c ~= G.Card and y > c.AbsolutePosition.Y + c.AbsoluteSize.Y / 2 then
				order += 1
			end
		end
		return col, order
	end

	Connect(head.InputBegan, function(i)
		if not Library.DragCards then
			return
		end
		if i.UserInputType ~= Enum.UserInputType.MouseButton1 and i.UserInputType ~= Enum.UserInputType.Touch then
			return
		end
		dragging, moved, start = true, false, i.Position
		ghostHome = G.Card.Parent
	end)
	Connect(UserInputService.InputChanged, function(i)
		if
			not dragging
			or (i.UserInputType ~= Enum.UserInputType.MouseMovement and i.UserInputType ~= Enum.UserInputType.Touch)
		then
			return
		end
		local d = i.Position - start
		if not moved and math.abs(d.X) + math.abs(d.Y) < 6 then
			return
		end
		if not moved then
			moved = true
			placeholder = Create("Frame", {
				Size = UDim2.new(1, 0, 0, G.Card.AbsoluteSize.Y),
				BackgroundTransparency = 0.85,
				LayoutOrder = G.Card.LayoutOrder,
				Theme = { BackgroundColor3 = "Accent" },
				Parent = ghostHome,
			})
			Corner(placeholder, 8)
			local w, pos = G.Card.AbsoluteSize.X, G.Card.AbsolutePosition
			G.Card.Parent = W.Gui
			G.Card.Size = UDim2.fromOffset(w, 0)
			G.Card.Position = UDim2.fromOffset(pos.X, pos.Y)
			G.Card.ZIndex = 60
		end
		G.Card.Position = UDim2.fromOffset(G.Card.Position.X.Offset + d.X, G.Card.Position.Y.Offset + d.Y)
		start = i.Position
		local col, order = drop(i.Position.X, i.Position.Y)
		placeholder.Parent = col
		placeholder.LayoutOrder = order
		for n, c in cards(col) do
			if c ~= G.Card then
				c.LayoutOrder = n >= order and n + 1 or n
			end
		end
	end)
	Connect(UserInputService.InputEnded, function(i)
		if
			not dragging
			or (i.UserInputType ~= Enum.UserInputType.MouseButton1 and i.UserInputType ~= Enum.UserInputType.Touch)
		then
			return
		end
		dragging = false
		if not moved then
			return
		end
		local col, order = placeholder.Parent, placeholder.LayoutOrder
		placeholder:Destroy()
		placeholder = nil
		G.Card.Parent = col
		G.Card.Size = UDim2.new(1, 0, 0, 0)
		G.Card.Position = UDim2.fromOffset(0, 0)
		G.Card.ZIndex = 1
		G.Card.LayoutOrder = order
		saveSpot()
	end)

	function G:ResetPosition()
		local layout = ReadLayout()
		layout[key] = nil
		SaveLayout(layout)
		if self.HomeColumn then
			self.Card.Parent = self.HomeColumn
			self.Card.LayoutOrder = self.HomeOrder
		end
	end
	Connect(head.MouseButton2Click, function()
		Library:ShowContextMenu({
			{
				Text = "Pop out",
				Icon = "external-link",
				Callback = function()
					G:PopOut()
				end,
			},
			{
				Text = "Reset position",
				Icon = "rotate-cw",
				Callback = function()
					G:ResetPosition()
				end,
			},
		})
	end)
end

function Tab:AddGroupbox(Name, iconOverride)
	local column = self:NextColumn()
	local G = setmetatable({ Window = self.Window, Tab = self, Name = Name, Entries = {}, Collapsed = false }, Groupbox)
	self.GroupCount += 1
	table.insert(self.Groupboxes, G)

	G.Card = Create("Frame", {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = self.GroupCount,
		Theme = { BackgroundColor3 = "Panel" },
		Parent = column,
	})
	Corner(G.Card, 8)
	pcall(function()
		local sh = Instance.new("UIShadow")
		sh.Color, sh.Transparency, sh.Spread, sh.Offset, sh.ZIndex =
			Color3.new(0, 0, 0), 0.5, UDim2.new(), UDim2.new(), -1
		sh.Parent = G.Card
	end)

	local head = Create("TextButton", {
		Size = UDim2.new(1, 0, 0, 34),
		BackgroundTransparency = 1,
		AutoButtonColor = false,
		Text = "",
		Parent = G.Card,
	})
	Create("ImageLabel", {
		Position = UDim2.fromOffset(14, 9),
		Size = UDim2.fromOffset(16, 16),
		BackgroundTransparency = 1,
		Image = Icon(iconOverride or GroupIcon(Name)),
		Theme = { ImageColor3 = "Accent" },
		Parent = head,
	})
	Label({
		Position = UDim2.fromOffset(38, 0),
		Size = UDim2.new(1, -70, 1, 0),
		Text = Name,
		FontFace = FONT.Bold,
		TextSize = 14,
		Theme = { TextColor3 = "TextBright" },
		Parent = head,
	})
	local chevron = Create("ImageLabel", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -12, 0.5, 0),
		Size = UDim2.fromOffset(16, 16),
		BackgroundTransparency = 1,
		Image = Icon("chevron-down"),
		Theme = { ImageColor3 = "SubText" },
		Parent = head,
	})

	Create("Frame", {
		Position = UDim2.fromOffset(12, 33),
		Size = UDim2.new(1, -24, 0, 1),
		BorderSizePixel = 0,
		Theme = { BackgroundColor3 = "Divider" },
		Parent = G.Card,
	})

	G.Body = Create("Frame", {
		Position = UDim2.fromOffset(0, 34),
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		Parent = G.Card,
	})
	G.List = List(G.Body, 10)
	Pad(G.Body, 14, 14, 10, 14)

	local function setCollapsed(state, instant)
		G.Collapsed = state
		chevron.Rotation = state and -90 or 0
		local full = G.List.AbsoluteContentSize.Y + 24
		if instant then
			G.Body.Visible = not state
		elseif state then
			G.Body.AutomaticSize = Enum.AutomaticSize.None
			G.Body.Size = UDim2.new(1, 0, 0, full)
			Ease(G.Body, { Size = UDim2.new(1, 0, 0, 0) }, "Collapse").Completed:Once(function()
				if G.Collapsed then
					G.Body.Visible = false
				end
			end)
		else
			G.Body.Visible = true
			G.Body.AutomaticSize = Enum.AutomaticSize.None
			G.Body.Size = UDim2.new(1, 0, 0, 0)
			Ease(G.Body, { Size = UDim2.new(1, 0, 0, full) }, "Collapse").Completed:Once(function()
				if not G.Collapsed then
					G.Body.AutomaticSize = Enum.AutomaticSize.Y
				end
			end)
		end
		local file = ReadCollapse()
		file[self.Name .. "::" .. Name] = state or nil
		SaveCollapse(file)
	end
	Connect(head.MouseButton1Click, function()
		setCollapsed(not G.Collapsed)
	end)

	local saved = ReadCollapse()[self.Name .. "::" .. Name]
	if saved ~= nil then
		setCollapsed(saved, true)
	elseif Library.CollapseDefault then
		setCollapsed(true, true)
	end

	G.HomeColumn, G.HomeOrder = G.Card.Parent, G.Card.LayoutOrder
	MakeCardMovable(G, head, chevron)
	local spot = ReadLayout()[self.Name .. "::" .. Name]
	if spot and self.Columns[spot.col] then
		G.Card.Parent = self.Columns[spot.col]
		G.Card.LayoutOrder = spot.order
	end

	function G:Register(holder, text)
		table.insert(self.Entries, { Holder = holder, Text = text })
	end
	return G
end

local function EntryHolder(G, height)
	local holder = Create("Frame", { Size = UDim2.new(1, 0, 0, height), BackgroundTransparency = 1, Parent = G.Body })
	return holder
end

local function AddDesc(holder, text, yStart)
	if not text or text == "" then
		return yStart
	end
	local lbl = Label({
		Position = UDim2.fromOffset(0, yStart),
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Text = text,
		FontFace = FONT.Regular,
		TextSize = 12,
		TextWrapped = true,
		Theme = { TextColor3 = "SubText" },
		Parent = holder,
	})
	return lbl
end

function Groupbox:AddToggle(Flag, Options)
	Options = Options or {}
	local holder = Create("Frame", {
		Size = UDim2.new(1, 0, 0, 20),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Parent = self.Body,
	})
	local top = Create("Frame", { Size = UDim2.new(1, 0, 0, 20), BackgroundTransparency = 1, Parent = holder })

	local box = Create("Frame", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.fromScale(0, 0.5),
		Size = UDim2.fromOffset(16, 16),
		Theme = { BackgroundColor3 = "Element" },
		Parent = top,
	})
	Corner(box, 4)
	local stroke =
		Create("UIStroke", { Thickness = 1, Transparency = 0.3, Theme = { Color = "Divider" }, Parent = box })
	box.ZIndex = 2
	local boxGlow = Library:AddGlow(box, 0.5)
	local check = Create("ImageLabel", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(11, 11),
		BackgroundTransparency = 1,
		ImageTransparency = 1,
		Image = "rbxassetid://93912665739148",
		Theme = { ImageColor3 = "Check" },
		Parent = box,
	})
	Label({
		Position = UDim2.fromOffset(24, 0),
		Size = UDim2.new(1, -24, 1, 0),
		Text = Options.Text or Flag,
		FontFace = FONT.Medium,
		TextSize = 14,
		Theme = { TextColor3 = "Text" },
		Parent = top,
	})

	if Options.Description then
		local d = AddDesc(holder, Options.Description, 24)
	end

	local Toggle = { Value = Options.Default or false, Type = "Toggle", Callbacks = {} }
	function Toggle:SetValue(v)
		self.Value = v and true or false
		Library.Flags[Flag] = self.Value
		if self.Value then
			box.BackgroundColor3 = Library.Theme.Accent
			Ease(check, { ImageTransparency = 0 }, "Check")
			stroke.Transparency = 1
			Library:SetGlow(boxGlow, true)
		else
			box.BackgroundColor3 = Library.Theme.Element
			Ease(check, { ImageTransparency = 1 }, "Check")
			stroke.Transparency = 0.3
			Library:SetGlow(boxGlow, false)
		end
		if Options.Callback then
			pcall(Options.Callback, self.Value)
		end
		for _, cb in self.Callbacks do
			pcall(cb, self.Value)
		end
	end
	function Toggle:OnChanged(fn)
		table.insert(self.Callbacks, fn)
		return self
	end
	Library:OnThemeRefresh(function()
		box.BackgroundColor3 = Toggle.Value and Library.Theme.Accent or Library.Theme.Element
	end)
	function Toggle:GetState()
		return self.Value
	end

	local btn =
		Create("TextButton", { Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1, Text = "", Parent = top })
	Connect(btn.MouseButton1Click, function()
		Toggle:SetValue(not Toggle.Value)
	end)

	function Toggle:HideCheckbox()
		box.Visible = false
		if boxGlow then
			boxGlow.Enabled = false
			Library.Glows[boxGlow] = nil
		end
		for _, d in top:GetChildren() do
			if d:IsA("TextLabel") then
				d.Position = UDim2.fromOffset(0, 0)
			end
		end
	end

	Library.Options[Flag] = Toggle
	Library.Flags[Flag] = Toggle.Value
	if Toggle.Value then
		Toggle:SetValue(true)
	end
	if Library._ApplyPendingConfig then
		Library:_ApplyPendingConfig(Flag, Toggle)
	end
	self:Register(holder, Options.Text or Flag)
	table.insert(Library.SearchIndex, { Flag = Flag, Text = Options.Text or Flag, Tab = self.Tab.Name })
	Toggle.Box = top
	return Toggle
end

function Groupbox:AddSlider(Flag, Options)
	Options = Options or {}
	local min, max = Options.Min or 0, Options.Max or 100
	local decimals = Options.Decimals or 0
	local suffix = Options.Suffix or ""
	local function round(v)
		local m = 10 ^ decimals
		return math.floor(v * m + 0.5) / m
	end

	local hasDesc = Options.Description ~= nil
	local holder = Create("Frame", {
		Size = UDim2.new(1, 0, 0, hasDesc and 52 or 34),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Parent = self.Body,
	})
	Label({
		Size = UDim2.new(0.6, 0, 0, 16),
		Text = Options.Text or Flag,
		FontFace = FONT.Medium,
		TextSize = 14,
		Theme = { TextColor3 = "Text" },
		Parent = holder,
	})
	local valueLbl = Label({
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.new(0.4, 0, 0, 16),
		Text = "",
		FontFace = FONT.Regular,
		TextSize = 14,
		TextXAlignment = Enum.TextXAlignment.Right,
		Theme = { TextColor3 = "SubText" },
		Parent = holder,
	})

	local track = Create("Frame", {
		Position = UDim2.fromOffset(0, 20),
		Size = UDim2.new(1, 0, 0, 6),
		Theme = { BackgroundColor3 = "Track" },
		Parent = holder,
	})
	Corner(track, 3)
	local fill =
		Create("Frame", { Size = UDim2.fromScale(0, 1), Theme = { BackgroundColor3 = "Accent" }, Parent = track })
	Corner(fill, 3)
	local fillGlow = Library:AddGlow(fill, 0.5)
	local knob = Create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0, 0.5),
		Size = UDim2.fromOffset(12, 12),
		Theme = { BackgroundColor3 = "Knob" },
		ZIndex = 3,
		Parent = track,
	})
	Corner(knob, 6)
	Library:SetGlow(fillGlow, true)

	if hasDesc then
		AddDesc(holder, Options.Description, 30)
	end

	local Slider = { Value = Options.Default or min, Type = "Slider", Callbacks = {} }
	function Slider:SetValue(v, skip)
		v = math.clamp(round(v), min, max)
		self.Value = v
		Library.Flags[Flag] = v
		local alpha = (max - min) == 0 and 0 or (v - min) / (max - min)
		fill.Size = UDim2.fromScale(alpha, 1)
		knob.Position = UDim2.fromScale(alpha, 0.5)
		valueLbl.Text = (decimals == 0 and tostring(math.floor(v)) or string.format("%." .. decimals .. "f", v))
			.. suffix
		if not skip then
			if Options.Callback then
				pcall(Options.Callback, v)
			end
			for _, cb in self.Callbacks do
				pcall(cb, v)
			end
		end
	end
	function Slider:OnChanged(fn)
		table.insert(self.Callbacks, fn)
		return self
	end
	function Slider:SetMin(v)
		min = v
		self:SetValue(self.Value)
	end
	function Slider:SetMax(v)
		max = v
		self:SetValue(self.Value)
	end

	local sliding = false
	local function moveTo(x)
		local alpha = math.clamp((x - track.AbsolutePosition.X) / track.AbsoluteSize.X, 0, 1)
		Slider:SetValue(min + (max - min) * alpha)
	end
	local hit = Create("TextButton", {
		Position = UDim2.fromOffset(0, 14),
		Size = UDim2.new(1, 0, 0, 18),
		BackgroundTransparency = 1,
		Text = "",
		Parent = holder,
	})
	Connect(hit.InputBegan, function(i)
		if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
			sliding = true
			moveTo(i.Position.X)
			Tween(knob, { Size = UDim2.fromOffset(16, 16) }, 0.1)
		end
	end)
	Connect(UserInputService.InputChanged, function(i)
		if
			sliding
			and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch)
		then
			moveTo(i.Position.X)
		end
	end)
	Connect(UserInputService.InputEnded, function(i)
		if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
			if sliding then
				knob.Size = UDim2.fromOffset(12, 12)
			end
			sliding = false
		end
	end)

	Library.Options[Flag] = Slider
	Slider:SetValue(Slider.Value, true)
	if Library._ApplyPendingConfig then Library:_ApplyPendingConfig(Flag, Slider) end
	self:Register(holder, Options.Text or Flag)
	table.insert(Library.SearchIndex, { Flag = Flag, Text = Options.Text or Flag, Tab = self.Tab.Name })
	return Slider
end

function Groupbox:AddSectionLabel(Text)
	local holder = Create("Frame", { Size = UDim2.new(1, 0, 0, 16), BackgroundTransparency = 1, Parent = self.Body })
	local lbl = Label({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(0, 14),
		AutomaticSize = Enum.AutomaticSize.X,
		Text = Text,
		FontFace = FONT.Regular,
		TextSize = 11,
		TextXAlignment = Enum.TextXAlignment.Center,
		Theme = { TextColor3 = "DimText" },
		Parent = holder,
	})
	local w = TextWidth(Text, 11, FONT.Regular) / 2 + 8
	Create("Frame", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.fromScale(0, 0.5),
		Size = UDim2.new(0.5, -w, 0, 1),
		BorderSizePixel = 0,
		Theme = { BackgroundColor3 = "Divider" },
		Parent = holder,
	})
	Create("Frame", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.fromScale(1, 0.5),
		Size = UDim2.new(0.5, -w, 0, 1),
		BorderSizePixel = 0,
		Theme = { BackgroundColor3 = "Divider" },
		Parent = holder,
	})
	return {
		Type = "SectionLabel",
		SetText = function(_, t)
			lbl.Text = t
		end,
	}
end

function Library:ShowContextMenu(items)
	if self.ContextGui then
		self.ContextGui:Destroy()
	end
	local gui = Create("ScreenGui", {
		Name = HttpService:GenerateGUID(false),
		IgnoreGuiInset = true,
		DisplayOrder = 99998,
		ResetOnSpawn = false,
		Parent = GuiParent(),
	})
	self.ContextGui = gui
	local blocker =
		Create("TextButton", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "", Parent = gui })
	local h = #items * 26 + 8
	local menu =
		Create("Frame", { Size = UDim2.fromOffset(170, h), Theme = { BackgroundColor3 = "Panel" }, Parent = gui })
	Corner(menu, 6)
	Pad(menu, 4, 4, 4, 4)
	List(menu, 2)
	for i, it in items do
		if it.Divider then
			Create("Frame", {
				Size = UDim2.new(1, 0, 0, 1),
				BorderSizePixel = 0,
				LayoutOrder = i,
				Theme = { BackgroundColor3 = "Outline" },
				Parent = menu,
			})
		else
			local row = Create("TextButton", {
				Size = UDim2.new(1, 0, 0, 24),
				AutoButtonColor = false,
				Text = "",
				LayoutOrder = i,
				Theme = { BackgroundColor3 = "Panel" },
				Parent = menu,
			})
			Corner(row, 4)
			Label({
				Position = UDim2.fromOffset(8, 0),
				Size = UDim2.new(1, -30, 1, 0),
				Text = it.Text,
				TextSize = 14,
				Theme = { TextColor3 = it.Risky and "Risky" or "Text" },
				Parent = row,
			})
			if it.Icon then
				Create("ImageLabel", {
					AnchorPoint = Vector2.new(1, 0.5),
					Position = UDim2.new(1, -8, 0.5, 0),
					Size = UDim2.fromOffset(14, 14),
					BackgroundTransparency = 1,
					Image = Icon(it.Icon),
					Theme = { ImageColor3 = it.Risky and "Risky" or "DimText" },
					Parent = row,
				})
			end
			Connect(row.MouseEnter, function()
				Ease(row, { BackgroundColor3 = Library.Theme.Hover }, "Hover")
			end)
			Connect(row.MouseLeave, function()
				Ease(row, { BackgroundColor3 = Library.Theme.Panel }, "Hover")
			end)
			Connect(row.MouseButton1Click, function()
				gui:Destroy()
				self.ContextGui = nil
				if it.Callback then
					pcall(it.Callback)
				end
			end)
		end
	end
	local m, vp = UserInputService:GetMouseLocation(), workspace.CurrentCamera.ViewportSize
	menu.Position = UDim2.fromOffset(math.min(m.X + 2, vp.X - 170 - 8), math.min(m.Y + 2, vp.Y - h - 8))
	Appear(menu)
	Connect(blocker.MouseButton1Click, function()
		gui:Destroy()
		self.ContextGui = nil
	end)
	Connect(blocker.MouseButton2Click, function()
		gui:Destroy()
		self.ContextGui = nil
	end)
end

function Groupbox:AddDropdown(Flag, Options)
	Options = Options or {}
	local multi = Options.Multi or false
	local values = Options.Values or {}
	local hasDesc = Options.Description ~= nil

	local holder = Create("Frame", {
		Size = UDim2.new(1, 0, 0, hasDesc and 58 or 50),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Parent = self.Body,
	})
	Label({
		Size = UDim2.new(1, 0, 0, 16),
		Text = Options.Text or Flag,
		FontFace = FONT.Medium,
		TextSize = 14,
		Theme = { TextColor3 = "Text" },
		Parent = holder,
	})

	local field = Create("TextButton", {
		Position = UDim2.fromOffset(0, 20),
		Size = UDim2.new(1, 0, 0, 26),
		AutoButtonColor = false,
		Text = "",
		Theme = { BackgroundColor3 = "Element" },
		Parent = holder,
	})
	Corner(field, 6)
	Connect(field.MouseEnter, function()
		Ease(field, { BackgroundColor3 = Library.Theme.Hover }, "Hover")
	end)
	Connect(field.MouseLeave, function()
		Ease(field, { BackgroundColor3 = Library.Theme.Element }, "Hover")
	end)
	local valueLbl = Label({
		Position = UDim2.fromOffset(10, 0),
		Size = UDim2.new(1, -36, 1, 0),
		Text = "--",
		FontFace = FONT.Medium,
		TextSize = 14,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Theme = { TextColor3 = "TextBright" },
		Parent = field,
	})
	local arrow = Create("ImageLabel", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -8, 0.5, 0),
		Size = UDim2.fromOffset(16, 16),
		BackgroundTransparency = 1,
		Image = Icon("chevron-down"),
		Theme = { ImageColor3 = "SubText" },
		Parent = field,
	})

	if hasDesc then
		AddDesc(holder, Options.Description, 50)
	end

	local Dropdown = {
		Value = Options.Default or (multi and {} or nil),
		Type = "Dropdown",
		Values = values,
		Callbacks = {},
		Open = false,
	}

	local listPos = Create("Frame", {
		Position = UDim2.fromOffset(0, 50),
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Parent = holder,
	})
	local list = Create("Frame", {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		ClipsDescendants = true,
		Visible = false,
		Theme = { BackgroundColor3 = "Element" },
		Parent = listPos,
	})
	Corner(list, 7)
	Create("UIStroke", { Thickness = 1, Transparency = 0.35, Theme = { Color = "Outline" }, Parent = list })
	local inner = Create("Frame", {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Parent = list,
	})
	List(inner, 0)
	Pad(inner, 4, 4, 4, 4)

	local function label()
		if multi then
			local picked = {}
			for k, v in Dropdown.Value do
				if v then
					table.insert(picked, k)
				end
			end
			return #picked > 0 and table.concat(picked, ", ") or "--"
		end
		return Dropdown.Value and tostring(Dropdown.Value) or "--"
	end

	local rows = {}
	local function rebuild()
		for _, r in rows do
			r:Destroy()
		end
		table.clear(rows)
		for i, opt in Dropdown.Values do
			local row = Create("TextButton", {
				Size = UDim2.new(1, 0, 0, 26),
				BackgroundTransparency = 1,
				AutoButtonColor = false,
				Text = "",
				LayoutOrder = i,
				Parent = inner,
			})
			Corner(row, 4)
			local on = multi and Dropdown.Value[opt] or (Dropdown.Value == opt)
			local txt = Label({
				Position = UDim2.fromOffset(10, 0),
				Size = UDim2.new(1, -32, 1, 0),
				Text = tostring(opt),
				FontFace = FONT.Medium,
				TextSize = 14,
				Theme = { TextColor3 = on and "Accent" or "Text" },
				Parent = row,
			})
			local tick = Create("ImageLabel", {
				AnchorPoint = Vector2.new(1, 0.5),
				Position = UDim2.new(1, -8, 0.5, 0),
				Size = UDim2.fromOffset(14, 14),
				BackgroundTransparency = 1,
				Image = Icon("check"),
				ImageTransparency = on and 0 or 1,
				Theme = { ImageColor3 = "Accent" },
				Parent = row,
			})
			Connect(row.MouseEnter, function()
				Tween(row, { BackgroundColor3 = Library.Theme.Hover }, 0.1)
				row.BackgroundTransparency = 0
			end)
			Connect(row.MouseLeave, function()
				row.BackgroundTransparency = 1
			end)
			Connect(row.MouseButton1Click, function()
				if multi then
					Dropdown.Value[opt] = not Dropdown.Value[opt] or nil
					txt.TextColor3 = Dropdown.Value[opt] and Library.Theme.Accent or Library.Theme.Text
					tick.ImageTransparency = Dropdown.Value[opt] and 0 or 1
				else
					Dropdown:SetValue(opt)
					Dropdown:Toggle(false)
				end
				valueLbl.Text = label()
				if multi then
					Dropdown:_fire()
				end
			end)
			rows[i] = row
		end
	end

	function Dropdown:Toggle(state)
		self.Open = state == nil and not self.Open or state
		arrow.Rotation = self.Open and 180 or 0
		list.AutomaticSize = Enum.AutomaticSize.None
		if self.Open then
			Library:ClosePopup(self)
			Library.OpenPopup = self
			list.Visible = true
			list.Size = UDim2.new(1, 0, 0, 0)
			Ease(list, { Size = UDim2.new(1, 0, 0, inner.AbsoluteSize.Y) }, "Drop")
			Appear(list)
		else
			local tw = Ease(list, { Size = UDim2.new(1, 0, 0, 0) }, "Drop")
			tw.Completed:Once(function()
				if not self.Open then
					list.Visible = false
				end
			end)
		end
	end
	function Dropdown:_fire()
		Library.Flags[Flag] = self.Value
		if Options.Callback then
			pcall(Options.Callback, self.Value)
		end
		for _, cb in self.Callbacks do
			pcall(cb, self.Value)
		end
	end
	function Dropdown:SetValue(v, skip)
		-- A malformed saved value must not break label()/rebuild() for multi dropdowns.
		self.Value = multi and ((type(v) == "table") and v or {}) or v
		valueLbl.Text = label()
		rebuild()
		if not skip then
			self:_fire()
		end
	end
	function Dropdown:SetValues(list2)
		self.Values = list2 or {}
		rebuild()
	end
	function Dropdown:OnChanged(fn)
		table.insert(self.Callbacks, fn)
		return self
	end
	Dropdown.Refresh = Dropdown.SetValues

	Connect(field.MouseButton1Click, function()
		Dropdown:Toggle()
	end)
	rebuild()
	valueLbl.Text = label()
	Library.Options[Flag] = Dropdown
	if Dropdown.Value ~= nil then
		Library.Flags[Flag] = Dropdown.Value
	end
	if Library._ApplyPendingConfig then Library:_ApplyPendingConfig(Flag, Dropdown) end
	self:Register(holder, Options.Text or Flag)
	table.insert(Library.SearchIndex, { Flag = Flag, Text = Options.Text or Flag, Tab = self.Tab.Name })
	return Dropdown
end

function Library:ClosePopup(except)
	if self.OpenPopup and self.OpenPopup ~= except and self.OpenPopup.Toggle then
		self.OpenPopup:Toggle(false)
	end
	if self.OpenPopup == except then
		return
	end
	self.OpenPopup = nil
end

function Groupbox:AddInput(Flag, Options)
	Options = Options or {}
	local hasDesc = Options.Description ~= nil
	local holder = Create("Frame", {
		Size = UDim2.new(1, 0, 0, hasDesc and 62 or 44),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Parent = self.Body,
	})
	Label({
		Size = UDim2.new(1, 0, 0, 16),
		Text = Options.Text or Flag,
		FontFace = FONT.Medium,
		TextSize = 13,
		Theme = { TextColor3 = "Text" },
		Parent = holder,
	})
	local field = Create("Frame", {
		Position = UDim2.fromOffset(0, 20),
		Size = UDim2.new(1, 0, 0, 26),
		Theme = { BackgroundColor3 = "Element" },
		Parent = holder,
	})
	Corner(field, 6)
	local box = Create("TextBox", {
		Position = UDim2.fromOffset(10, 0),
		Size = UDim2.new(1, -20, 1, 0),
		BackgroundTransparency = 1,
		Text = Options.Default or "",
		PlaceholderText = Options.Placeholder or "",
		FontFace = FONT.Medium,
		TextSize = 13,
		TextXAlignment = Enum.TextXAlignment.Left,
		ClearTextOnFocus = Options.ClearOnFocus or false,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Theme = { TextColor3 = "TextBright", PlaceholderColor3 = "SubText" },
		Parent = field,
	})
	if hasDesc then
		AddDesc(holder, Options.Description, 54)
	end

	local Input = { Value = Options.Default or "", Type = "Input", Callbacks = {} }
	function Input:SetValue(v)
		-- Never persist the literal string "nil" for a missing saved value.
		box.Text = (v == nil and "") or tostring(v)
		self.Value = box.Text
		Library.Flags[Flag] = self.Value
	end
	function Input:OnChanged(fn)
		table.insert(self.Callbacks, fn)
		return self
	end
	local function fire()
		Input.Value = box.Text
		Library.Flags[Flag] = box.Text
		if Options.Callback then
			pcall(Options.Callback, box.Text)
		end
		for _, cb in Input.Callbacks do
			pcall(cb, box.Text)
		end
	end
	Connect(box.FocusLost, function(enter)
		if not Options.EnterOnly or enter then
			fire()
		end
	end)
	if not Options.EnterOnly then
		Connect(box:GetPropertyChangedSignal("Text"), function()
			if not box:IsFocused() then
				return
			end
			Input.Value = box.Text
			Library.Flags[Flag] = box.Text
		end)
	end

	Library.Options[Flag] = Input
	Library.Flags[Flag] = Input.Value
	if Library._ApplyPendingConfig then Library:_ApplyPendingConfig(Flag, Input) end
	self:Register(holder, Options.Text or Flag)
	table.insert(Library.SearchIndex, { Flag = Flag, Text = Options.Text or Flag, Tab = self.Tab.Name })
	return Input
end

function Groupbox:AddButton(Options)
	if type(Options) == "string" then
		Options = { Text = Options }
	end
	Options = Options or {}
	local holder = Create(
		"Frame",
		{ Size = UDim2.new(1, 0, 0, Options.Description and 42 or 26), BackgroundTransparency = 1, Parent = self.Body }
	)
	local btn = Create("TextButton", {
		Size = UDim2.new(1, 0, 0, 26),
		AutoButtonColor = false,
		Text = Options.Text or "Button",
		FontFace = FONT.Medium,
		TextSize = 14,
		Theme = { BackgroundColor3 = "Element", TextColor3 = "TextBright" },
		Parent = holder,
	})
	Corner(btn, 6)
	if Options.Color == "Risky" or Options.Risky then
		btn.TextColor3 = Library.Theme.Risky
		if Library.Registry[btn] then Library.Registry[btn].TextColor3 = "Risky" end
	end
	if Options.Color == "Danger" or Options.Danger then
		btn.TextColor3 = Library.Theme.Danger
		if Library.Registry[btn] then Library.Registry[btn].TextColor3 = "Danger" end
	end
	if Options.Description then
		AddDesc(holder, Options.Description, 28)
	end

	Connect(btn.MouseEnter, function()
		Ease(btn, { BackgroundColor3 = Library.Theme.Hover }, "Hover")
	end)
	Connect(btn.MouseLeave, function()
		Ease(btn, { BackgroundColor3 = Library.Theme.Element }, "Hover")
	end)
	local last = 0
	Connect(btn.MouseButton1Click, function()
		if Options.DoubleClick and os.clock() - last > 0.4 then
			last = os.clock()
			btn.Text = "Are you sure?"
			task.delay(1, function()
				btn.Text = Options.Text or "Button"
			end)
			return
		end
		local txt = btn.TextColor3
		btn.BackgroundColor3, btn.TextColor3 = Library.Theme.Accent, Library.Theme.Check
		Tween(btn, { BackgroundColor3 = Library.Theme.Element, TextColor3 = txt })
		Pop(btn)
		if Options.Func then
			pcall(Options.Func)
		end
		if Options.Callback then
			pcall(Options.Callback)
		end
	end)

	local B = { Type = "Button" }
	function B:SetText(t)
		btn.Text = t
	end
	local cbFn = Options.Func or Options.Callback
	if cbFn then
		table.insert(Library.Buttons, { name = Options.Text or "Button", fn = cbFn })
	end
	self:Register(holder, Options.Text)
	return B
end

function Groupbox:AddLabel(Text, Color)
	local holder = Create("Frame", {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Parent = self.Body,
	})
	local lbl = Label({
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Text = Text,
		FontFace = FONT.Regular,
		TextSize = 13,
		TextWrapped = true,
		Theme = { TextColor3 = "SubText" },
		Parent = holder,
	})
	if Color then
		lbl.TextColor3 = Color
	end
	local L = { Type = "Label" }
	function L:SetText(t)
		lbl.Text = t
	end
	self:Register(holder, Text)
	return L
end

function Groupbox:AddDivider()
	local holder = Create("Frame", { Size = UDim2.new(1, 0, 0, 7), BackgroundTransparency = 1, Parent = self.Body })
	Create("Frame", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.fromScale(0, 0.5),
		Size = UDim2.new(1, 0, 0, 1),
		BorderSizePixel = 0,
		Theme = { BackgroundColor3 = "Divider" },
		Parent = holder,
	})
	return { Type = "Divider" }
end

function Groupbox:AddColorPicker(Flag, Options)
	Options = Options or {}
	local holder = Create("Frame", { Size = UDim2.new(1, 0, 0, 24), BackgroundTransparency = 1, Parent = self.Body })
	Label({
		Size = UDim2.new(1, -40, 1, 0),
		Text = Options.Text or Flag,
		FontFace = FONT.Medium,
		TextSize = 13,
		Theme = { TextColor3 = "Text" },
		Parent = holder,
	})
	local swatch = Create("TextButton", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.fromScale(1, 0.5),
		Size = UDim2.fromOffset(32, 18),
		BackgroundColor3 = Options.Default or Color3.new(1, 1, 1),
		AutoButtonColor = false,
		Text = "",
		Parent = holder,
	})
	Corner(swatch, 5)
	Create("UIStroke", { Thickness = 1, Transparency = 0.4, Theme = { Color = "Divider" }, Parent = swatch })

	local Picker = { Value = Options.Default or Color3.new(1, 1, 1), Type = "ColorPicker", Callbacks = {} }
	function Picker:SetValue(c)
		self.Value = c
		swatch.BackgroundColor3 = c
		Library.Flags[Flag] = c
		if Options.Callback then
			pcall(Options.Callback, c)
		end
		for _, cb in self.Callbacks do
			pcall(cb, c)
		end
	end
	function Picker:OnChanged(fn)
		table.insert(self.Callbacks, fn)
		return self
	end
	Connect(swatch.MouseButton1Click, function()
		Library:OpenColorPicker(Picker, swatch)
	end)

	Library.Options[Flag] = Picker
	Library.Flags[Flag] = Picker.Value
	if Library._ApplyPendingConfig then
		Library:_ApplyPendingConfig(Flag, Picker)
	end
	self:Register(holder, Options.Text or Flag)
	return Picker
end

function Groupbox:AddButtonRow(a, b)
	local holder = Create("Frame", { Size = UDim2.new(1, 0, 0, 26), BackgroundTransparency = 1, Parent = self.Body })
	local out = {}
	for i, opt in { a, b } do
		local btn = Create("TextButton", {
			Position = UDim2.new(i == 1 and 0 or 0.5, i == 1 and 0 or 3, 0, 0),
			Size = UDim2.new(0.5, -3, 1, 0),
			AutoButtonColor = false,
			Text = opt.Text or "",
			FontFace = FONT.Medium,
			TextSize = 14,
			Theme = { BackgroundColor3 = "Element", TextColor3 = "TextBright" },
			Parent = holder,
		})
		Corner(btn, 6)
		if opt.Color == "Danger" then
			btn.TextColor3 = Library.Theme.Danger
			if Library.Registry[btn] then Library.Registry[btn].TextColor3 = "Danger" end
		end
		if opt.Color == "Risky" then
			btn.TextColor3 = Library.Theme.Risky
			if Library.Registry[btn] then Library.Registry[btn].TextColor3 = "Risky" end
		end
		Connect(btn.MouseEnter, function()
			Ease(btn, { BackgroundColor3 = Library.Theme.Hover }, "Hover")
		end)
		Connect(btn.MouseLeave, function()
			Ease(btn, { BackgroundColor3 = Library.Theme.Element }, "Hover")
		end)
		Connect(btn.MouseButton1Click, function()
			local txt = btn.TextColor3
			btn.BackgroundColor3, btn.TextColor3 = Library.Theme.Accent, Library.Theme.Check
			Tween(btn, { BackgroundColor3 = Library.Theme.Element, TextColor3 = txt })
			Pop(btn)
			if opt.Func then
				pcall(opt.Func)
			end
			if opt.Callback then
				pcall(opt.Callback)
			end
		end)
		out[i] = btn
	end
	self:Register(holder, (a.Text or "") .. " " .. (b.Text or ""))
	return out
end

function Library:OpenColorPicker(Picker, anchor)
	if self.PickerGui then
		self.PickerGui:Destroy()
	end
	local gui = Create("ScreenGui", {
		Name = HttpService:GenerateGUID(false),
		IgnoreGuiInset = true,
		DisplayOrder = 99998,
		ResetOnSpawn = false,
		Parent = GuiParent(),
	})
	self.PickerGui = gui
	local blocker =
		Create("TextButton", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "", Parent = gui })
	local pos = anchor.AbsolutePosition
	local pop = Create("Frame", {
		Position = UDim2.fromOffset(math.min(pos.X - 160, workspace.CurrentCamera.ViewportSize.X - 200), pos.Y + 24),
		Size = UDim2.fromOffset(190, 170),
		Theme = { BackgroundColor3 = "Panel" },
		Parent = gui,
	})
	Corner(pop, 8)
	Create("UIStroke", { Thickness = 1, Transparency = 0.4, Theme = { Color = "Divider" }, Parent = pop })

	local h, s, v = Picker.Value:ToHSV()
	local sat = Create("ImageButton", {
		Position = UDim2.fromOffset(10, 10),
		Size = UDim2.fromOffset(140, 110),
		BackgroundColor3 = Color3.fromHSV(h, 1, 1),
		AutoButtonColor = false,
		Parent = pop,
	})
	Corner(sat, 4)
	Create("UIGradient", {
		Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.new(1, 1, 1)),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 1) }),
		Parent = sat,
	})
	local black = Create(
		"Frame",
		{ Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0, Parent = sat }
	)
	Corner(black, 4)
	Create("UIGradient", {
		Rotation = 90,
		Color = ColorSequence.new(Color3.new(0, 0, 0), Color3.new(0, 0, 0)),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 0) }),
		Parent = black,
	})
	local cursor = Create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(8, 8),
		BackgroundColor3 = Color3.new(1, 1, 1),
		ZIndex = 5,
		Parent = sat,
	})
	Corner(cursor, 4)
	Create("UIStroke", { Thickness = 1.5, Color = Color3.new(0, 0, 0), Parent = cursor })

	local hueBar = Create("ImageButton", {
		Position = UDim2.fromOffset(158, 10),
		Size = UDim2.fromOffset(20, 110),
		AutoButtonColor = false,
		Parent = pop,
	})
	Corner(hueBar, 4)
	Create("UIGradient", {
		Rotation = 90,
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromHSV(0, 1, 1)),
			ColorSequenceKeypoint.new(0.17, Color3.fromHSV(0.17, 1, 1)),
			ColorSequenceKeypoint.new(0.33, Color3.fromHSV(0.33, 1, 1)),
			ColorSequenceKeypoint.new(0.5, Color3.fromHSV(0.5, 1, 1)),
			ColorSequenceKeypoint.new(0.67, Color3.fromHSV(0.67, 1, 1)),
			ColorSequenceKeypoint.new(0.83, Color3.fromHSV(0.83, 1, 1)),
			ColorSequenceKeypoint.new(1, Color3.fromHSV(1, 1, 1)),
		}),
		Parent = hueBar,
	})
	local hueCursor = Create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, h),
		Size = UDim2.new(1, 4, 0, 3),
		BackgroundColor3 = Color3.new(1, 1, 1),
		ZIndex = 5,
		Parent = hueBar,
	})
	Create("UIStroke", { Thickness = 1, Color = Color3.new(0, 0, 0), Parent = hueCursor })

	local function apply()
		sat.BackgroundColor3 = Color3.fromHSV(h, 1, 1)
		cursor.Position = UDim2.fromScale(s, 1 - v)
		hueCursor.Position = UDim2.fromScale(0.5, h)
		Picker:SetValue(Color3.fromHSV(h, s, v))
	end
	apply()
	local draggingSat, draggingHue
	Connect(sat.InputBegan, function(i)
		if i.UserInputType == Enum.UserInputType.MouseButton1 then
			draggingSat = true
		end
	end)
	Connect(hueBar.InputBegan, function(i)
		if i.UserInputType == Enum.UserInputType.MouseButton1 then
			draggingHue = true
		end
	end)
	Connect(UserInputService.InputEnded, function(i)
		if i.UserInputType == Enum.UserInputType.MouseButton1 then
			draggingSat, draggingHue = false, false
		end
	end)
	Connect(UserInputService.InputChanged, function(i)
		if i.UserInputType ~= Enum.UserInputType.MouseMovement then
			return
		end
		if draggingSat then
			s = math.clamp((i.Position.X - sat.AbsolutePosition.X) / sat.AbsoluteSize.X, 0, 1)
			v = 1 - math.clamp((i.Position.Y - sat.AbsolutePosition.Y) / sat.AbsoluteSize.Y, 0, 1)
			apply()
		elseif draggingHue then
			h = math.clamp((i.Position.Y - hueBar.AbsolutePosition.Y) / hueBar.AbsoluteSize.Y, 0, 1)
			apply()
		end
	end)
	Connect(blocker.MouseButton1Click, function()
		gui:Destroy()
		self.PickerGui = nil
	end)
end

local KEY_SHORT = {
	[Enum.KeyCode.LeftShift] = "LShift",
	[Enum.KeyCode.RightShift] = "RShift",
	[Enum.KeyCode.LeftControl] = "LCtrl",
	[Enum.KeyCode.RightControl] = "RCtrl",
	[Enum.KeyCode.LeftAlt] = "LAlt",
	[Enum.UserInputType.MouseButton1] = "MB1",
	[Enum.UserInputType.MouseButton2] = "MB2",
	[Enum.UserInputType.MouseButton3] = "MB3",
}
local function KeyName(input)
	if KEY_SHORT[input] then
		return KEY_SHORT[input]
	end
	if typeof(input) == "EnumItem" then
		return input.Name
	end
	return "None"
end

function Library:BindKeybind(parentToggle, Options)
	Options = Options or {}
	local cog = Create("ImageButton", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.fromScale(1, 0.5),
		Size = UDim2.fromOffset(16, 16),
		BackgroundTransparency = 1,
		Image = Icon("settings"),
		Theme = { ImageColor3 = "SubText" },
		Parent = parentToggle.Box,
	})
	local Key = { Value = Options.Default, Mode = Options.Mode or "Toggle", Type = "Keybind", Callbacks = {} }

	-- Register the key picker as an option so SaveConfig/LoadConfig persist the bind
	-- (e.g. Lock On on MB3). Without this only the toggle value was saved.
	local keyFlag = Options.Flag or Options.Name
	if not keyFlag then
		for flag, opt in pairs(Library.Options) do
			if opt == parentToggle then
				keyFlag = tostring(flag) .. "_Keybind"
				break
			end
		end
	end
	if keyFlag then
		Key.Flag = keyFlag
		Library.Options[keyFlag] = Key
		Library.Flags[keyFlag] = Key.Value
		if Library._ApplyPendingConfig then
			Library:_ApplyPendingConfig(keyFlag, Key)
		end
	end

	local pill = Create("TextButton", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.fromScale(1, 0.5),
		Size = UDim2.fromOffset(44, 18),
		AutoButtonColor = false,
		Text = KeyName(Key.Value),
		FontFace = FONT.Medium,
		TextSize = 11,
		Theme = { BackgroundColor3 = "Element", TextColor3 = "SubText" },
		Parent = parentToggle.Box,
	})
	Corner(pill, 4)
	pill.Visible = Key.Value ~= nil
	cog.Position = UDim2.fromScale(1, 0.5)

	local listening = false
	Connect(cog.MouseButton1Click, function()
		listening = true
		pill.Visible = true
		pill.Text = "..."
		Library.Binding = true
	end)
	Connect(pill.MouseButton1Click, function()
		listening = true
		pill.Text = "..."
		Library.Binding = true
	end)
	Connect(UserInputService.InputBegan, function(input, gpe)
		if listening then
			local v = input.KeyCode ~= Enum.KeyCode.Unknown and input.KeyCode or input.UserInputType
			if input.KeyCode == Enum.KeyCode.Escape or input.KeyCode == Enum.KeyCode.Backspace then
				v = nil
			end
			-- Delegate to the setter so Mode == "None" also updates Library.ToggleKey.
			Key:SetValue(v)
			listening = false
			task.defer(function()
				Library.Binding = false
			end)
			return
		end
		if gpe or not Key.Value then
			return
		end
		local match = (input.KeyCode == Key.Value) or (input.UserInputType == Key.Value)
		if match then
			if Key.Mode == "Toggle" then
				parentToggle:SetValue(not parentToggle.Value)
			elseif Key.Mode == "Hold" then
				parentToggle:SetValue(true)
			end
			if Key.Mode == "None" then
				Library.ToggleKey = Key.Value
			end
			if Options.Callback then
				pcall(Options.Callback)
			end
		end
	end)
	Connect(UserInputService.InputEnded, function(input)
		if Key.Mode == "Hold" and Key.Value and (input.KeyCode == Key.Value or input.UserInputType == Key.Value) then
			parentToggle:SetValue(false)
		end
	end)
	function Key:SetValue(v)
		self.Value = v
		if self.Flag then Library.Flags[self.Flag] = v end
		pill.Text = KeyName(v)
		pill.Visible = v ~= nil
		if Options.Mode == "None" and v then
			Library.ToggleKey = v
		end
	end
	parentToggle.KeyPicker = Key
	return Key
end
function Library:AddKeyPicker(toggle, opts)
	return self:BindKeybind(toggle, opts)
end

function Library:Notify(Options)
	if type(Options) == "string" then
		Options = { Title = "Aero", Description = Options }
	end
	if not self.NotifyGui then
		self.NotifyGui = Create("ScreenGui", {
			Name = HttpService:GenerateGUID(false),
			IgnoreGuiInset = true,
			DisplayOrder = 99997,
			ResetOnSpawn = false,
			Parent = GuiParent(),
		})
		self.NotifyHolder = Create("Frame", {
			AnchorPoint = Vector2.new(1, 1),
			Position = UDim2.new(1, -16, 1, -16),
			Size = UDim2.new(0, 280, 1, -32),
			BackgroundTransparency = 1,
			Parent = self.NotifyGui,
		})
		List(
			self.NotifyHolder,
			8,
			Enum.FillDirection.Vertical,
			Enum.HorizontalAlignment.Right,
			Enum.VerticalAlignment.Bottom
		)
	end
	local card = Create("Frame", {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Parent = self.NotifyHolder,
	})
	local body = Create("CanvasGroup", {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		GroupTransparency = 1,
		Position = UDim2.fromOffset(30, 0),
		Theme = { BackgroundColor3 = "Panel" },
		Parent = card,
	})
	Corner(body, 8)
	Create("UIStroke", { Thickness = 1, Transparency = 0.5, Theme = { Color = "Divider" }, Parent = body })
	Create(
		"Frame",
		{ Size = UDim2.new(0, 3, 1, 0), BorderSizePixel = 0, Theme = { BackgroundColor3 = "Accent" }, Parent = body }
	)
	local pad = Create("Frame", {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Parent = body,
	})
	Pad(pad, 14, 12, 10, 10)
	List(pad, 2)
	Label({
		Size = UDim2.new(1, 0, 0, 16),
		Text = Options.Title or "Aero",
		FontFace = FONT.SemiBold,
		TextSize = 13,
		Theme = { TextColor3 = "TextBright" },
		Parent = pad,
	})
	if Options.Description then
		Label({
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			Text = Options.Description,
			FontFace = FONT.Regular,
			TextSize = 12,
			TextWrapped = true,
			Theme = { TextColor3 = "SubText" },
			Parent = pad,
		})
	end

	Tween(body, { GroupTransparency = 0, Position = UDim2.fromOffset(0, 0) }, 0.3)
	task.delay(Options.Time or 4, function()
		Tween(body, { GroupTransparency = 1, Position = UDim2.fromOffset(30, 0) }, 0.3)
		task.delay(0.3, function()
			card:Destroy()
		end)
	end)
end

function Library:CreateSettingsTab(W)
	local cat
	for _, c in W.Categories do
		if c.Name == "SETTINGS" or c.Name == "Other" then
			cat = c
			break
		end
	end
	cat = cat or W:AddCategory("Other")
	local tab = cat:AddTab("Settings", "settings")
	local folder = W.Config.Folder or Library.Folder
	local function cfgPath(n)
		return folder .. "/configs/" .. n .. ".json"
	end
	pcall(function()
		if makefolder then
			if not isfolder(folder) then
				makefolder(folder)
			end
			if not isfolder(folder .. "/configs") then
				makefolder(folder .. "/configs")
			end
		end
	end)
	local function listConfigs()
		local out = {}
		pcall(function()
			for _, f in listfiles(folder .. "/configs") do
				local n = f:match("([^/\\]+)%.json$")
				if n then
					table.insert(out, n)
				end
			end
		end)
		return out
	end

	local cfg = tab:AddGroupbox("Configs", "folder")
	cfg:AddInput("_ZeroConfigName", { Text = "", Placeholder = "config name" })
	local cfgList = cfg:AddDropdown("_ZeroConfigList", { Text = "", Values = listConfigs() })
	cfg:AddButtonRow({
		Text = "Create",
		Func = function()
			local n = Library.Flags._ZeroConfigName
			if not n or n == "" then
				return Library:Notify({ Title = "Configs", Description = "Type a name first." })
			end
			Library:SaveConfig(cfgPath(n))
			cfgList:SetValues(listConfigs())
			Library:Notify({ Title = "Configs", Description = "Created " .. n })
		end,
	}, {
		Text = "Save",
		Func = function()
			local n = Library.Flags._ZeroConfigList or Library.Flags._ZeroConfigName
			if n and n ~= "" then
				Library:SaveConfig(cfgPath(n))
				Library:Notify({ Title = "Configs", Description = "Saved " .. n })
			end
		end,
	})
	local statusLbl
	cfg:AddButtonRow({
		Text = "Load",
		Func = function()
			local n = Library.Flags._ZeroConfigList
			if n then
				local ok = Library:LoadConfig(cfgPath(n))
				if ok then Library.LoadedConfig = n end
				Library:_RefreshConfigStatus()
				Library:Notify({
					Title = "Configs",
					Description = ok and ("Loaded " .. n) or ("Failed to load " .. n),
				})
			end
		end,
	}, {
		Text = "Delete",
		Color = "Danger",
		Func = function()
			local n = Library.Flags._ZeroConfigList
			if n then
				pcall(delfile, cfgPath(n))
				cfgList:SetValues(listConfigs())
				Library:Notify({ Title = "Configs", Description = "Deleted " .. n })
			end
		end,
	})
	cfg:AddButtonRow({
		Text = "Set autoload",
		Func = function()
			local n = Library.Flags._ZeroConfigList
			if n then
				pcall(writefile, folder .. "/autoload.txt", n)
				Library.AutoloadName = n
				statusLbl:SetText("loaded: " .. (Library.LoadedConfig or "none") .. "   |   autoload: " .. n)
			end
		end,
	}, {
		Text = "Clear autoload",
		Func = function()
			pcall(delfile, folder .. "/autoload.txt")
			Library.AutoloadName = nil
			statusLbl:SetText("loaded: " .. (Library.LoadedConfig or "none") .. "   |   autoload: none")
		end,
	})
	Library.AutoloadName = SafeFile(readfile, folder .. "/autoload.txt")
	if (not Library.AutoloadName or Library.AutoloadName == "") and folder ~= "Aero" then
		local legacy = SafeFile(readfile, "Aero/autoload.txt")
		if legacy and legacy ~= "" then Library.AutoloadName = legacy end
	end
	statusLbl = cfg:AddLabel(
		"loaded: " .. (Library.LoadedConfig or "none") .. "   |   autoload: " .. (Library.AutoloadName or "none")
	)
	Library._ConfigStatusLabel = statusLbl
	function Library:_RefreshConfigStatus()
		local lbl = self._ConfigStatusLabel
		if lbl and lbl.SetText then
			lbl:SetText("loaded: " .. (self.LoadedConfig or "none") .. "   |   autoload: " .. (self.AutoloadName or "none"))
		end
	end
	cfg:AddDropdown(
		"_ZeroAutoloadMode",
		{ Text = "Autoload mode", Values = { "All accounts", "Per account" }, Default = "All accounts" }
	)
	cfg:AddToggle("_ZeroAutosave", { Text = "Autosave loaded config", Default = true })
	cfg:AddButton({
		Text = "Refresh list",
		Func = function()
			cfgList:SetValues(listConfigs())
			Library:Notify({ Title = "Configs", Description = "List refreshed" })
		end,
	})

	local menu = tab:AddGroupbox("Menu", "sliders")
	local keyRow = menu:AddToggle("_ZeroToggleMenuRow", { Text = "Toggle menu" })
	keyRow:HideCheckbox()
	Library:BindKeybind(keyRow, { Default = Library.ToggleKey, Mode = "None" })
	menu:AddToggle("_ZeroAutoHide", {
		Text = "Auto hide UI after execute",
		Default = false,
		Callback = function(v)
			if v then
				W:SetVisible(false)
			end
		end,
	})
	menu:AddToggle("_ZeroWatermark", {
		Text = "Watermark",
		Default = true,
		Callback = function(v)
			Library:SetWatermark(v, W.Config.Title, W.Config.GameName)
		end,
	})
	menu:AddToggle("_ZeroMobileToggle", {
		Text = "Mobile toggle button",
		Default = false,
		Callback = function(v)
			Library:SetMobileButton(v, W)
		end,
	})
	menu:AddToggle("_ZeroDimBackground", {
		Text = "Dim background",
		Default = false,
		Callback = function(v)
			W:SetDimBackground(v)
		end,
	})
	menu:AddDropdown("_ZeroWeather", {
		Text = "Weather",
		Values = Library.WeatherKinds,
		Default = "Off",
		Callback = function(v)
			Library:SetWeather({ Kind = v })
		end,
	})
	menu:AddDropdown("_ZeroWeatherArea", {
		Text = "Weather area",
		Values = { "Inside UI", "Whole screen" },
		Default = "Inside UI",
		Callback = function(v)
			Library:SetWeather({ Area = v })
		end,
	})
	menu:AddSlider("_ZeroWeatherAmount", {
		Text = "Weather amount",
		Min = 25,
		Max = 200,
		Default = 100,
		Suffix = "%",
		Callback = function(v)
			Library:SetWeather({ Amount = v / 100 })
		end,
	})
	menu:AddSlider("_ZeroWeatherSize", {
		Text = "Weather size",
		Min = 50,
		Max = 200,
		Default = 100,
		Suffix = "%",
		Callback = function(v)
			Library:SetWeather({ Size = v / 100 })
		end,
	})
	menu:AddToggle("_ZeroDragCards", {
		Text = "Draggable cards",
		Default = true,
		Callback = function(v)
			Library.DragCards = v
		end,
	})
	menu:AddToggle("_ZeroCollapseSidebar", {
		Text = "Collapse sidebar",
		Default = false,
		Callback = function(v)
			for _, c in W.Categories do
				c:SetCollapsed(v)
			end
		end,
	})
	menu:AddButton({
		Text = "Reset card layout",
		Func = function()
			pcall(delfile, Library.LayoutFile)
			Library:Notify({ Title = "Menu", Description = "Card layout reset. Reload to see it." })
		end,
	})
	menu:AddToggle("_ZeroAutoScale", {
		Text = "Auto scale to screen",
		Default = false,
		Callback = function(v)
			if not v then
				return W:SetScale(Library.Flags._ZeroUIScale or 1)
			end
			local vp = workspace.CurrentCamera.ViewportSize
			W:SetScale(math.clamp(math.min(vp.X / 1280, vp.Y / 800), 0.6, 1.4))
		end,
	})
	menu:AddSlider("_ZeroUIScale", {
		Text = "UI scale",
		Min = 0.6,
		Max = 1.5,
		Default = 1,
		Decimals = 2,
		Suffix = "x",
		Callback = function(v)
			W:SetScale(v)
		end,
	})
	menu:AddDropdown("_ZeroFont", {
		Text = "Font",
		Values = Library.FontNames,
		Default = "Builder Sans",
		Callback = function(v)
			Library:SetFont(v)
		end,
	})
	menu:AddButton({
		Text = "Unload",
		Color = "Risky",
		DoubleClick = true,
		Func = function()
			W:Unload()
		end,
	})

	local th = tab:AddGroupbox("Theme", "palette")
	th:AddDropdown("_ZeroTheme", {
		Text = "Preset",
		Values = Library.PresetNames,
		Default = Library.ThemeName,
		Callback = function(v)
			Library:ApplyTheme(v)
			Library:ApplyGlow()
		end,
	})
	th:AddToggle("_ZeroWindowGlow", {
		Text = "Window glow",
		Default = false,
		Callback = function(v)
			Library.Glow.Window = v
			if W.Glow then
				Tween(W.Glow, { ImageTransparency = v and 0.25 or 1 }, 0.2)
			end
		end,
	})
	th:AddToggle("_ZeroElementGlow", {
		Text = "Element glow",
		Default = true,
		Callback = function(v)
			Library.Glow.Element = v
			Library:ApplyGlow()
		end,
	})
	th:AddSlider("_ZeroCardOpacity", {
		Text = "Card opacity",
		Min = 0.3,
		Max = 1,
		Default = 1,
		Decimals = 2,
		Callback = function(v)
			Library.Opacity.Card = v
			for obj, props in Library.Registry do
				if props.BackgroundColor3 == "Panel" and obj.Parent then
					obj.BackgroundTransparency = 1 - v
				end
			end
		end,
	})
	th:AddSlider("_ZeroWindowOpacity", {
		Text = "Window opacity",
		Min = 0.3,
		Max = 1,
		Default = 1,
		Decimals = 2,
		Callback = function(v)
			Library.Opacity.Window = v
			if W.Main then
				W.Main.GroupTransparency = 1 - v
			end
		end,
	})
	th:AddSectionLabel("gradient")
	th:AddToggle("_ZeroAccentGradient", {
		Text = "Accent gradient",
		Default = false,
		Callback = function(v)
			Library.Gradient.Accent = v
		end,
	})
	th:AddSlider("_ZeroGradientAngle", {
		Text = "Gradient angle",
		Min = 0,
		Max = 360,
		Default = 45,
		Suffix = "deg",
		Callback = function(v)
			Library.Gradient.Angle = v
			if W.WindowGradient then
				W.WindowGradient.Rotation = v
			end
		end,
	})
	th:AddToggle("_ZeroShimmer", {
		Text = "Shimmer",
		Default = false,
		Callback = function(v)
			Library.Gradient.Shimmer = v
		end,
	})
	th:AddToggle("_ZeroWindowGradient", {
		Text = "Window gradient",
		Default = false,
		Callback = function(v)
			Library.Gradient.Window = v
			if W.WindowGradient then
				W.WindowGradient.Enabled = v
				W.WindowGradient.Color = ColorSequence.new(Library.Theme.Background, Library.Theme.Panel)
			end
		end,
	})

	th:AddDivider()
	for _, row in
		{
			{ "Background", "Background" },
			{ "Panel", "Panel" },
			{ "Element", "Element" },
			{ "Hover", "Hover" },
			{ "Outline", "Outline" },
			{ "Accent", "Accent" },
			{ "Accent 2", "Accent2" },
			{ "Text", "Text" },
			{ "DimText", "DimText" },
			{ "Risky", "Risky" },
		}
	do
		th:AddColorPicker("_ZeroColor_" .. row[2], {
			Text = row[1],
			Default = Library.Theme[row[2]],
			Callback = function(c)
				Library:SetThemeColor(row[2], c)
			end,
		})
	end

	th:AddSectionLabel("wallpaper")
	th:AddInput("_ZeroWallpaperURL", { Text = "", Placeholder = "image url or rbxassetid://..." })
	th:AddSlider("_ZeroWallpaperDim", {
		Text = "Wallpaper dim",
		Min = 0,
		Max = 1,
		Default = 0.7,
		Decimals = 2,
		Callback = function(v)
			Library:SetWallpaper(nil, v)
		end,
	})
	th:AddButtonRow({
		Text = "Apply wallpaper",
		Func = function()
			Library:SetWallpaper(Library.Flags._ZeroWallpaperURL, Library.Flags._ZeroWallpaperDim)
		end,
	}, {
		Text = "Clear",
		Func = function()
			Library:SetWallpaper(false)
		end,
	})

	th:AddSectionLabel("icon")
	th:AddInput("_ZeroIconURL", { Text = "", Placeholder = "image url or rbxassetid://..." })
	th:AddButtonRow({
		Text = "Apply icon",
		Func = function()
			Library:SetIcon(Library.Flags._ZeroIconURL)
		end,
	}, {
		Text = "Reset",
		Func = function()
			Library:SetIcon(nil)
		end,
	})

	th:AddSectionLabel("pattern")
	th:AddDropdown("_ZeroPattern", {
		Text = "Pattern",
		Values = { "None", "Dots", "Grid", "Diagonal", "Noise" },
		Default = "None",
		Callback = function(v)
			Library:SetPattern(v)
		end,
	})
	th:AddSlider("_ZeroPatternStrength", {
		Text = "Pattern strength",
		Min = 0,
		Max = 100,
		Default = 12,
		Suffix = "%",
		Callback = function(v)
			Library:SetPattern(nil, v)
		end,
	})

	th:AddSectionLabel("your themes")
	th:AddInput("_ZeroThemeName", { Text = "", Placeholder = "theme name" })
	local presetDrop = Library.Options._ZeroTheme
	th:AddButtonRow({
		Text = "Create",
		Func = function()
			local n = Library.Flags._ZeroThemeName
			if not n or n == "" then
				return Library:Notify({ Title = "Theme", Description = "Type a theme name first." })
			end
			Library:SaveUserTheme(n)
			presetDrop:SetValues(Library.PresetNames)
			Library:Notify({ Title = "Theme", Description = "Saved " .. n .. ". Pick it in Preset." })
		end,
	}, {
		Text = "Delete",
		Color = "Risky",
		Func = function()
			local n = Library.Flags._ZeroThemeName
			if n and Library:DeleteUserTheme(n) then
				presetDrop:SetValues(Library.PresetNames)
				Library:Notify({ Title = "Theme", Description = "Deleted " .. n })
			end
		end,
	})
	th:AddLabel("Create saves the colours on screen under the name; pick it in Preset to use it.")

	-- Respect saved config when present (e.g. watermark disabled by player)
	local wm = Library.Flags._ZeroWatermark
	if wm == nil then wm = true end
	Library:SetWatermark(wm, W.Config.Title, W.Config.GameName)
	return tab
end

local function SerializeValue(v)
	if typeof(v) == "Color3" then
		return { __t = "Color3", v.R, v.G, v.B }
	end
	if typeof(v) == "EnumItem" then
		return { __t = "Enum", tostring(v) }
	end
	return v
end
local function DeserializeValue(v)
	if type(v) == "table" and v.__t == "Color3" then
		return Color3.new(v[1], v[2], v[3])
	end
	if type(v) == "table" and v.__t == "Enum" then
		local raw = v.name or v[2] or v[1]
		if type(raw) ~= "string" then return nil end
		-- Keybinds are often saved as short names (MouseButton3, RightShift).
		local direct = Enum.UserInputType[raw] or Enum.KeyCode[raw]
		if direct then return direct end
		local path = string.split(raw, ".")
		local e = Enum
		for i = 2, #path do
			if not e then return nil end
			e = e[path[i]]
		end
		if typeof(e) == "EnumItem" then return e end
		return nil
	end
	return v
end

function Library:SaveConfig(path)
	local data = {}
	for flag, opt in pairs(self.Options) do
		-- Save user settings (including UI/menu toggles like watermark) so configs remember them.
		-- Skip only transient/internal menu-row helper if ever added.
		local skip = false
		if flag == "_ZeroToggleMenuRow" then
			-- keybind is useful to persist; don't skip
			skip = false
		end
		if not skip then
			if opt.Type == "Keybind" then
				data[flag] = opt.Value and { __t = "Enum", name = tostring(opt.Value) } or false
			else
				data[flag] = SerializeValue(opt.Value)
			end
		end
	end
	pcall(writefile, path, HttpService:JSONEncode(data))
end

function Library:AutosaveConfig()
	if self.Unloaded or self.LoadingConfig or self.SuppressAutosave or not self.Flags._ZeroAutosave then
		return
	end
	if self.AutosavePending then
		return
	end
	self.AutosavePending = true
	task.defer(function()
		self.AutosavePending = false
		if self.Unloaded or self.LoadingConfig or self.SuppressAutosave or not self.Flags._ZeroAutosave then
			return
		end
		local folder = self.Folder
		if not folder or folder == "" then
			folder = self.Window and self.Window.Config
				and (self.Window.Config.Folder or self.Window.Config.ConfigFolder) or "Aero"
		end
		pcall(function()
			if makefolder and not isfolder(folder) then makefolder(folder) end
			if makefolder and not isfolder(folder .. "/configs") then makefolder(folder .. "/configs") end
		end)
		local name = self.LoadedConfig or self.AutoloadName
		if not name or name == "" then
			name = "AutoSave"
			self.LoadedConfig = name
			self.AutoloadName = name
			local marker = folder .. "/autoload.txt"
			if isfile and not isfile(marker) then
				pcall(writefile, marker, name)
			end
		end
		self:SaveConfig(folder .. "/configs/" .. tostring(name) .. ".json")
		if self._RefreshConfigStatus then self:_RefreshConfigStatus() end
	end)
end

function Library:_ApplyPendingConfig(flag, opt)
	local pending = self.PendingConfig
	if not pending or pending[flag] == nil or not opt or not opt.SetValue then
		return false
	end
	local v = pending[flag]
	-- Applying a delayed saved value must not trigger an autosave snapshot
	-- while the rest of the options are still being registered.
	self.LoadingConfig = true
	local ok = pcall(opt.SetValue, opt, DeserializeValue(v))
	self.LoadingConfig = false
	if ok then
		pending[flag] = nil
		return true
	end
	return false
end

function Library:LoadConfig(path)
	local raw = SafeFile(readfile, path)
	if not raw then
		return false
	end
	local ok, data = pcall(HttpService.JSONDecode, HttpService, raw)
	if not ok or type(data) ~= "table" then
		return false
	end
	self.PendingConfig = self.PendingConfig or {}
	-- merge so later option registrations (created after load) can still receive saved values
	for k, v in pairs(data) do
		self.PendingConfig[k] = v
	end
	self.LoadingConfig = true
	local applied = 0
	for flag, v in pairs(data) do
		local opt = self.Options[flag]
		if opt and opt.SetValue then
			local s = pcall(opt.SetValue, opt, DeserializeValue(v))
			if s then
				applied = applied + 1
				self.PendingConfig[flag] = nil
			end
		end
	end
	self.LoadingConfig = false
	local success = applied > 0 or next(data) == nil
	if success then
		self.LoadedConfig = tostring(path):match("([^/\\]+)%.json$") or self.LoadedConfig
		if self._RefreshConfigStatus then self:_RefreshConfigStatus() end
	end
	return success
end

function Library:TryAutoload(folder)
	folder = folder or self.Folder or (self.Window and self.Window.Config and (self.Window.Config.Folder or self.Window.Config.ConfigFolder)) or "Aero"
	self.Folder = folder
	task.spawn(function()
		local win = self.Window
		local function stillValid()
			return not self.Unloaded and self.Window == win
		end
		local function done()
			-- Unblock autosave once the saved config (if any) has been applied.
			self.SuppressAutosave = false
		end
		local function ensureDir(dir)
			pcall(function()
				if makefolder and not isfolder(dir) then makefolder(dir) end
				if makefolder and not isfolder(dir .. "/configs") then makefolder(dir .. "/configs") end
			end)
		end
		ensureDir(folder)
		if not stillValid() then done() return end

		local name = SafeFile(readfile, folder .. "/autoload.txt")
		local loadFolder = folder
		-- legacy fallback: older UI versions saved to default "Aero" while scripts passed a different folder
		if (not name or name == "") and folder ~= "Aero" then
			local legacy = SafeFile(readfile, "Aero/autoload.txt")
			if legacy and legacy ~= "" then
				name = legacy
				loadFolder = "Aero"
			end
		end
		if not name or name == "" then
			done()
			return
		end

		-- wait for options to exist (scripts register them after window creation)
		local deadline = os.clock() + 8
		while os.clock() < deadline do
			if not stillValid() then done() return end
			local count = 0
			for flag, opt in pairs(self.Options) do
				if type(flag) == "string" and not flag:find("^_Zero") and opt and opt.SetValue then
					count = count + 1
					if count >= 5 then break end
				end
			end
			if count >= 5 then break end
			task.wait(0.25)
		end
		if not stillValid() then done() return end

		local path = loadFolder .. "/configs/" .. tostring(name) .. ".json"
		local ok = self:LoadConfig(path)
		-- fallback: try the other folder if mismatch
		if not ok and loadFolder ~= folder then
			ok = self:LoadConfig(folder .. "/configs/" .. tostring(name) .. ".json")
			if ok then loadFolder = folder end
		end
		if ok then
			self.AutoloadName = name
			self.LoadedConfig = name
			self.Folder = folder -- keep canonical folder
			-- if loaded from legacy folder, migrate the marker AND the JSON,
			-- otherwise the next launch reads the marker but finds no config.
			if loadFolder ~= folder then
				pcall(writefile, folder .. "/autoload.txt", tostring(name))
				local target = folder .. "/configs/" .. tostring(name) .. ".json"
				if not isfile or not isfile(target) then
					local raw = SafeFile(readfile, loadFolder .. "/configs/" .. tostring(name) .. ".json")
					if raw then pcall(writefile, target, raw) end
				end
			end
			if self._RefreshConfigStatus then pcall(function() self:_RefreshConfigStatus() end) end
			self:Notify({ Title = "Configs", Description = "Autoloaded " .. tostring(name), Time = 3 })
		else
			-- still show which config was attempted (helps debug), but keep as autoload target
			self.AutoloadName = name
			if self._RefreshConfigStatus then pcall(function() self:_RefreshConfigStatus() end) end
			self:Notify({ Title = "Configs", Description = "Autoload found '" .. tostring(name) .. "' but failed to load", Time = 4 })
		end
		done()
	end)
	return true
end

function Groupbox:AddTable(TitleText, Options)
	Options = Options or {}
	local rows = Options.Rows or {}
	local holder = Create("Frame", {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Parent = self.Body,
	})
	local grid = Create("Frame", {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Parent = holder,
	})
	Create("UIGridLayout", {
		CellSize = UDim2.new(1 / (Options.Columns or 3), -6, 0, 48),
		CellPadding = UDim2.fromOffset(6, 6),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = grid,
	})

	local T = { Cells = {}, Type = "Table" }
	local function cell(value, label)
		local c = Create("Frame", { Theme = { BackgroundColor3 = "Element" }, Parent = grid })
		Corner(c, 6)
		local vl = Label({
			Position = UDim2.fromOffset(10, 8),
			Size = UDim2.new(1, -20, 0, 18),
			Text = tostring(value),
			FontFace = FONT.Bold,
			TextSize = 15,
			Theme = { TextColor3 = "TextBright" },
			Parent = c,
		})
		Label({
			Position = UDim2.fromOffset(10, 28),
			Size = UDim2.new(1, -20, 0, 14),
			Text = tostring(label),
			FontFace = FONT.Regular,
			TextSize = 11,
			Theme = { TextColor3 = "SubText" },
			Parent = c,
		})
		return vl
	end
	for _, r in rows do
		T.Cells[r[2] or r[1]] = cell(r[1], r[2])
	end
	function T:Set(label, value)
		if self.Cells[label] then
			self.Cells[label].Text = tostring(value)
		end
	end
	self:Register(holder, TitleText)
	return T
end

function Groupbox:AddDataTable(Flag, Options)
	Options = Options or {}
	local cols = Options.Columns or {}
	local holder = Create("Frame", {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Parent = self.Body,
	})
	if Options.Text then
		Label({
			Size = UDim2.new(1, 0, 0, 18),
			Text = Options.Text,
			TextSize = 14,
			Theme = { TextColor3 = "Text" },
			Parent = holder,
		})
	end
	local top = Options.Text and 22 or 0
	local box = Create("Frame", {
		Position = UDim2.fromOffset(0, top),
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Parent = holder,
	})
	List(box, 2)

	local fixed, flex = 0, 0
	for _, c in cols do
		if c.Width then
			fixed += c.Width
		else
			flex += 1
		end
	end
	local function widthOf(c)
		return c.Width and UDim.new(c.Width, 0) or UDim.new((1 - fixed) / math.max(flex, 1), 0)
	end

	local T = { Rows = Options.Rows or {}, SortKey = nil, SortDesc = false, Type = "DataTable" }
	local headCells = {}
	local head =
		Create("Frame", { Size = UDim2.new(1, 0, 0, 22), BackgroundTransparency = 1, LayoutOrder = 0, Parent = box })
	List(head, 0, Enum.FillDirection.Horizontal)
	for i, c in cols do
		local cell = Create("TextButton", {
			Size = UDim2.new(widthOf(c).Scale, 0, 1, 0),
			BackgroundTransparency = 1,
			AutoButtonColor = false,
			Text = "",
			LayoutOrder = i,
			Parent = head,
		})
		local lbl = Label({
			Position = UDim2.fromOffset(10, 0),
			Size = UDim2.new(1, -14, 1, 0),
			Text = c.Name,
			FontFace = FONT.Medium,
			TextSize = 12,
			TextXAlignment = c.Align == "Right" and Enum.TextXAlignment.Right or Enum.TextXAlignment.Left,
			Theme = { TextColor3 = "DimText" },
			Parent = cell,
		})
		local arrow = Create("ImageLabel", {
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -2, 0.5, 0),
			Size = UDim2.fromOffset(10, 10),
			BackgroundTransparency = 1,
			Image = Icon("chevron-up"),
			ImageTransparency = 1,
			Theme = { ImageColor3 = "Accent" },
			Parent = cell,
		})
		headCells[i] = { label = lbl, arrow = arrow, key = c.Key or c.Name }
		Connect(cell.MouseButton1Click, function()
			local k = c.Key or c.Name
			if T.SortKey == k then
				T.SortDesc = not T.SortDesc
			else
				T.SortKey, T.SortDesc = k, false
			end
			T:Render()
		end)
	end

	local footer = Label({
		Size = UDim2.new(1, 0, 0, 18),
		Text = "",
		FontFace = FONT.Regular,
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Right,
		LayoutOrder = 1e6,
		Theme = { TextColor3 = "DimText" },
		Parent = box,
	})
	local rowFrames = {}

	function T:Render()
		for _, f in rowFrames do
			f:Destroy()
		end
		table.clear(rowFrames)
		local rows = table.clone(self.Rows)
		if self.SortKey then
			table.sort(rows, function(a, b)
				local x, y = a[self.SortKey], b[self.SortKey]
				local nx, ny = tonumber(x), tonumber(y)
				if nx and ny then
					x, y = nx, ny
				else
					x, y = tostring(x or ""), tostring(y or "")
				end
				if self.SortDesc then
					return x > y
				end
				return x < y
			end)
		end
		for _, h in headCells do
			local on = h.key == self.SortKey
			h.label.TextColor3 = on and Library.Theme.Accent or Library.Theme.DimText
			h.arrow.ImageTransparency = on and 0 or 1
			h.arrow.Rotation = (on and self.SortDesc) and 180 or 0
		end
		for i, r in rows do
			local line = Create("Frame", {
				Size = UDim2.new(1, 0, 0, 24),
				LayoutOrder = i,
				Theme = { BackgroundColor3 = "Element" },
				Parent = box,
			})
			Corner(line, 4)
			List(line, 0, Enum.FillDirection.Horizontal)
			for j, c in cols do
				local v = r[c.Key or c.Name]
				Label({
					Size = UDim2.new(widthOf(c).Scale, 0, 1, 0),
					Text = v == nil and "-" or tostring(v),
					TextSize = 13,
					LayoutOrder = j,
					TextXAlignment = c.Align == "Right" and Enum.TextXAlignment.Right or Enum.TextXAlignment.Left,
					Theme = { TextColor3 = "Text" },
					Parent = line,
				}).Position =
					UDim2.fromOffset(10, 0)
			end
			Pad(line, 10, 4, 0, 0)
			rowFrames[i] = line
		end
		footer.Text = #rows .. (#rows == 1 and " row" or " rows")
	end
	function T:SetRows(rows)
		self.Rows = rows or {}
		self:Render()
	end
	function T:AddRow(r)
		table.insert(self.Rows, r)
		self:Render()
	end
	function T:Clear()
		self.Rows = {}
		self:Render()
	end
	T:Render()
	Library:OnThemeRefresh(function()
		if holder.Parent then
			T:Render()
		end
	end)
	if Flag then
		Library.Options[Flag] = T
	end
	self:Register(holder, Options.Text or Flag)
	return T
end

function Window:AddHomeTab(Options)
	Options = Options or {}
	local cat = self.Categories[1] or self:AddCategory("Main")
	local tab = cat:AddTab(Options.Name or "Home", "house")
	local discord = Options.Discord or "discord.gg/JsvkjpZYnw"

	local quick = tab:AddGroupbox("Quick actions", "zap")
	quick:AddButtonRow({
		Text = "Copy Discord",
		Func = function()
			pcall(setclipboard, discord)
			Library:Notify({ Title = "Discord", Description = "Copied " .. discord })
		end,
	}, {
		Text = "Load last config",
		Func = function()
			local folder = self.Config.Folder or Library.Folder
			local name = Library.LoadedConfig or SafeFile(readfile, folder .. "/autoload.txt")
			if name then
				Library:LoadConfig(folder .. "/configs/" .. name .. ".json")
				Library:Notify({ Title = "Configs", Description = "Loaded " .. name })
			else
				Library:Notify({ Title = "Configs", Description = "No config saved yet" })
			end
		end,
	})
	quick:AddButtonRow({
		Text = "Rejoin",
		Func = function()
			TeleportService:TeleportToPlaceInstance(game.PlaceId, game.JobId, LocalPlayer)
		end,
	}, {
		Text = "Server hop",
		Func = function()
			local ok, body = pcall(function()
				return game:HttpGet(
					"https://games.roblox.com/v1/games/" .. game.PlaceId .. "/servers/Public?sortOrder=Asc&limit=100"
				)
			end)
			local data = ok and HttpService:JSONDecode(body)
			for _, sv in data and data.data or {} do
				if sv.id ~= game.JobId and sv.playing < sv.maxPlayers then
					return TeleportService:TeleportToPlaceInstance(game.PlaceId, sv.id, LocalPlayer)
				end
			end
			Library:Notify({ Title = "Server hop", Description = "No other server found" })
		end,
	})
	quick:AddButton({
		Text = "Toggle watermark",
		Func = function()
			local on = not (Library.WatermarkGui and Library.WatermarkGui.Enabled)
			Library:SetWatermark(on, self.Config.Title, self.Config.GameName)
			if Library.Options._ZeroWatermark then
				Library.Options._ZeroWatermark.Value = on
			end
		end,
	})

	local status = tab:AddGroupbox("Status", "clock")
	local cards = status:AddTable("Status", {
		Columns = 3,
		Rows = {
			{ "0s", "session" },
			{ "0", "features on" },
			{ "0", "fps" },
			{ "0 ms", "ping" },
			{ "0 / 0", "players" },
			{ self.ExpiresText or "lifetime", "key time" },
		},
	})
	local function since(sec)
		sec = math.floor(sec)
		if sec < 60 then
			return sec .. "s"
		end
		if sec < 3600 then
			return string.format("%dm %02ds", sec // 60, sec % 60)
		end
		return string.format("%dh %02dm", sec // 3600, sec % 3600 // 60)
	end
	task.spawn(function()
		while self.Gui.Parent do
			local on = 0
			for flag, opt in Library.Options do
				if opt.Type == "Toggle" and opt.Value and not flag:find("^_Zero") then
					on += 1
				end
			end
			local ping = 0
			pcall(function()
				ping = math.floor(StatsService.Network.ServerStatsItem["Data Ping"]:GetValue())
			end)
			cards:Set("session", since(os.clock() - Library.Started))
			cards:Set("features on", on)
			cards:Set("fps", math.floor(1 / RunService.RenderStepped:Wait()))
			cards:Set("ping", ping .. " ms")
			cards:Set("players", #Players:GetPlayers() .. " / " .. tostring(Players.MaxPlayers or 0))
			task.wait(1)
		end
	end)

	if Options.Stats then
		local stats = tab:AddGroupbox("Stats", "chart-bar")
		local rows = {}
		for _, st in Options.Stats do
			table.insert(rows, { st.Value or "-", st.Label })
		end
		local statCards = stats:AddTable("Stats", { Columns = 3, Rows = rows })
		task.spawn(function()
			while self.Gui.Parent do
				for _, st in Options.Stats do
					if st.Get then
						local ok, v = pcall(st.Get)
						if ok then
							statCards:Set(st.Label, v)
						end
					end
				end
				task.wait(1)
			end
		end)
	end

	local acct = tab:AddGroupbox("Account", "key")
	local keyRow = Create("Frame", { Size = UDim2.new(1, 0, 0, 20), BackgroundTransparency = 1, Parent = acct.Body })
	Label({
		Size = UDim2.new(0.5, 0, 1, 0),
		Text = "Key status",
		TextSize = 14,
		Theme = { TextColor3 = "Text" },
		Parent = keyRow,
	})
	Label({
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.new(0.5, 0, 1, 0),
		Text = Options.KeyStatus or "Premium",
		FontFace = FONT.Bold,
		TextSize = 14,
		TextXAlignment = Enum.TextXAlignment.Right,
		Theme = { TextColor3 = "Accent" },
		Parent = keyRow,
	})
	acct:AddButton({
		Text = "Replace key",
		Func = function()
			if Options.OnReplaceKey then
				pcall(Options.OnReplaceKey)
			else
				Library:Notify({ Title = "Account", Description = "Run the loader again with your new key." })
			end
		end,
	})
	return tab
end

function Library:SetupQueueOnTeleport(script)
	self.QueueScript = script
	local q = queue_on_teleport or (syn and syn.queue_on_teleport) or queueonteleport
	if not q or not script then
		return false
	end
	Connect(
		TeleportService.LocalPlayerArrivedFromTeleport and TeleportService.LocalPlayerArrivedFromTeleport
			or TeleportService.TeleportInitFailed,
		function() end
	)
	pcall(q, script)
	return true
end

Library.Minecraftia = FONT.SemiBold
Library.CreateThreads = Library.CreateThreads or function(self, ...) end
function Library:CreateObjects(...) end
function Library:Update(...) end
function Library:AddTarget(...) end
function Library:RemoveTarget(...) end
function Library:InitEsp(...) end
function Library:CalculateBox(...) end
function Library:CreateSettingsTabCompat(W)
	return self:CreateSettingsTab(W)
end

local _origCreateWindow = Library.CreateWindow
function Library:CreateWindow(Config)
	local W = _origCreateWindow(self, Config)
	task.defer(function()
		self:HookSearch(W)
		if Config and Config.QueueScript then
			self:SetupQueueOnTeleport(Config.QueueScript)
		end
	end)
	return W
end

return Library
