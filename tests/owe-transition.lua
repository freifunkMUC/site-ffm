local script = assert(arg[1], 'pass the path to the patched Gluon wireless upgrade script')
local radios = {
	{['.name'] = 'radio0', band = '2g'},
	{['.name'] = 'radio1', band = '5g'},
}

local function run(override, defaults, mfp, open_ssid, owe_ssid)
	local sections = {}
	local uci = {}

	function uci:get(config, section, option)
		if config == 'gluon' then
			return override
		end
		return sections[section] and sections[section][option]
	end

	function uci:get_list()
		return {'client'}
	end

	function uci:section(_, _, name, values)
		sections[name] = values
	end

	function uci:set(_, section, option, value)
		sections[section][option] = value
	end

	function uci:save() end

	package.loaded['simple-uci'] = {cursor = function() return uci end}
	package.loaded['gluon.util'] = {contains = function() return true end}
	package.loaded['gluon.wireless'] = {
		foreach_radio = function(_, callback)
			for index, radio in ipairs(radios) do
				callback(radio, index - 1, {
					channel = function() return 1 end,
					ap = {
						ssid = function() return open_ssid end,
						owe_ssid = function() return owe_ssid end,
						owe_transition_mode = function() return defaults[index] end,
					},
				})
			end
		end,
		supports_channel = function() return true end,
		device_supports_mfp = function() return mfp end,
		get_wlan_mac = function() return '02:00:00:00:00:01' end,
	}

	dofile(script)
	return sections
end

local function check_pair(sections, index, enabled)
	local client = assert(sections['client_radio' .. index])
	local owe = assert(sections['owe_radio' .. index])
	assert(client.owe_transition_ifname == (enabled and 'owe' .. index or nil))
	assert(owe.owe_transition_ifname == (enabled and 'client' .. index or nil))
	assert(owe.hidden == (enabled and '1' or nil))
end

local defaults = {true, false}
local sections = run(nil, defaults, true, 'open', 'encrypted')
check_pair(sections, 0, true)
check_pair(sections, 1, false)

sections = run('1', defaults, true, 'open', 'encrypted')
check_pair(sections, 0, true)
check_pair(sections, 1, true)

sections = run('0', defaults, true, 'open', 'encrypted')
check_pair(sections, 0, false)
check_pair(sections, 1, false)

sections = run('1', defaults, false, 'open', 'encrypted')
assert(sections.client_radio0 and not sections.owe_radio0)
assert(not sections.client_radio0.owe_transition_ifname)

sections = run('1', defaults, true, 'open', nil)
assert(sections.client_radio0 and not sections.owe_radio0)
assert(not sections.client_radio0.owe_transition_ifname)

sections = run('1', defaults, true, nil, 'encrypted')
assert(not sections.client_radio0 and sections.owe_radio0)
assert(not sections.owe_radio0.owe_transition_ifname)
assert(not sections.owe_radio0.hidden)

print('OWE transition configuration tests passed')
