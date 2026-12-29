-- Purchases through Bridge: catalog, purchase, restore.
-- Order: grant -> save -> the cloud confirms -> consume. If the game closes or the network fails in
-- between, the purchase stays unconsumed and restore() finishes the job on the next launch or on another
-- device; a receipt that was already granted never pays twice.
local bridge = require "main.modules.bridge"
local save = require "main.modules.save"
local products = require "main.modules.products"
local progress = require "main.modules.progress"

local M = {}

M.catalog = {} -- [id] = { price = "99 YAN", image = url }
M.loaded = false
local busy = false

function M._reset() M.catalog, M.loaded, busy = {}, false, false end
function M.supported() return bridge.is("payments", "is_supported") end
function M.is_busy() return busy end

-- A product is shown only when the portal has it in the catalog and it can be bought now.
function M.item(id) return M.catalog[id] end
function M.available(id) return M.catalog[id] ~= nil and not save.is_blocked() and progress.product_open(id) end
function M.any()
	for _, p in ipairs(products.LIST) do if M.available(p.id) then return true end end
	return false
end

local function price_text(item)
	if type(item.price) == "string" and item.price:find("%d") then return item.price end
	if item.priceValue ~= nil then return tostring(item.priceValue) .. " " .. tostring(item.priceCurrencyCode or "") end
	return nil
end

function M.load_catalog(on_done)
	on_done = on_done or function() end
	if not M.supported() then on_done(false); return end
	local ok = bridge.call("payments", "get_catalog", function(_, list)
		M.catalog = {}
		for _, item in ipairs(type(list) == "table" and list or {}) do
			local price = price_text(item)
			if item.id and price and products.get(item.id) then
				M.catalog[item.id] = { price = price, image = item.priceCurrencyImage }
			end
		end
		M.loaded = true
		on_done(true)
	end, function() on_done(false) end)
	if not ok then on_done(false) end
end

local function deliver(id, token)
	local p = products.get(id)
	if not p then return false end
	local fresh = progress.grant_product(id, token)
	if p.kind == "use" then
		if not fresh then progress.save() end -- granted earlier, the cloud may still not know about it
		save.when_stored(function() bridge.call("payments", "consume_purchase", id, function() end, function() end) end)
	else
		save.flush()
	end
	return fresh
end

local function token_of(item)
	return type(item) == "table" and (item.purchaseToken or item.token or item.orderId) or nil
end

-- on_done("ok" | "cancel" | "unavailable" | "busy"), busy: the payment window is already open
function M.buy(id, on_done)
	if busy then on_done("busy"); return end
	if not M.available(id) then on_done("unavailable"); return end
	busy = true
	local called = false
	local function finish(status)
		if called then return end
		called, busy = true, false
		on_done(status)
	end
	local ok = bridge.call("payments", "purchase", id, {}, function(_, item)
		if called then return end
		deliver(id, token_of(item))
		finish("ok")
	end, function() finish("cancel") end)
	if not ok then finish("unavailable") end
end

-- Paid but not granted (the page was closed), and permanent purchases on a new device. on_done(list of ids)
function M.restore(on_done)
	on_done = on_done or function() end
	if not M.supported() or save.is_blocked() then on_done({}); return end
	local ok = bridge.call("payments", "get_purchases", function(_, list)
		local got = {}
		for _, item in ipairs(type(list) == "table" and list or {}) do
			local id = item.id or item.productID or item.productId
			if id and deliver(id, token_of(item)) then got[#got + 1] = id end
		end
		on_done(got)
	end, function() on_done({}) end)
	if not ok then on_done({}) end
end

return M
