CONWAY_DIM = 100

local UI_PADDING = 12
local SIDE_PANEL_WIDTH = 220
local CONTROLS_PANEL_HEIGHT = 230
local BUTTON_HEIGHT = 42
local BUTTON_GAP = 8
local DEFAULT_STEPS_PER_SECOND = 12
local MIN_STEPS_PER_SECOND = 1
local MAX_STEPS_PER_SECOND = 60
local MAX_SIMULATION_STEPS_PER_UPDATE = 6

local myShader
local canvas
local canvas2
local scale
local con_pos_x
local con_pos_y
local board_size
local info_panel_x
local info_panel_y
local pattern_panel_x
local pattern_panel_y
local fps = 0
local generation = 0
local paused = false
local queued_steps = 0
local accumulator = 0
local steps_per_second = DEFAULT_STEPS_PER_SECOND
local active_pattern_id = nil
local pattern_buttons = {}

local patterns = {
	{
		id = "simkin",
		label = "Simkin gun",
		rle = "2o5b2o$2o5b2o2$4b2o$4b2o5$22bo3bo$21bo4b2o$20b2o5b2o2b2o$21b2o4bo3b2o$22bo!"
	},
	{
		id = "gosper",
		label = "Gosper gun",
		rle = "24bo11b$22bobo11b$12b2o6b2o12b2o$11bo3bo4b2o12b2o$2o8bo5bo3b2o14b$2o8bo3bob2o4bobo11b$10bo5bo7bo11b$11bo3bo20b$12b2o!"
	},
	{
		id = "twogun",
		label = "Twin guns",
		rle = "27bo$27b4o$11bo16b4o$10bobo5b2o8bo2bo5b2o$3b2o3b2o3bo14b4o5b2o$3b2o3b2o3bo4bobob2o3b4o$8b2o3bo5b2o3bo2bo$10bobo10bo$11bo8bo2bo2$26bobo$28bo$24bo$26bo$25bo2$11b2o$11b2o4bo$2o6b2o6b5ob2o$2o5b3o5bo2b2o4bo$8b2o5b2o8bo12bo$11b2o4bo7bo10bobo$11b2o12bo11b2o$24bo8b2o$22b2o9bobo$35bo$35b2o!"
	},
	{
		id = "p156",
		label = "P156 8-gun",
		rle = "20b2o$20b2o$6b2o$5b2o$7bo$3bo$2b2o18b2o$2bobo17bo$22bo$23bo9$32bo2bo$33b3o$2o38b2o$2o38b2o$6b3o$6bo2bo9$18bo$19bo$19bo17bobo$18b2o18b2o$38bo$34bo$35b2o$34b2o$20b2o$20b2o!"
	},
	{
		id = "lwss_tagalong",
		label = "LWSS train",
		rle = "21bo3b$18b4o3b$13bo2bob2o5b$13bo11b$4o8bo3bob2o5b$o3bo5b2ob2obobob5o$o9b2obobobo2b5o$bo2bo2b2o2bo3b3o2bob2ob$6bo2bob2o12b$6bo4b2o12b$6bo2bob2o12b$bo2bo2b2o2bo3b3o2bob2ob$o9b2obobobo2b5o$o3bo5b2ob2obobob5o$4o8bo3bob2o5b$13bo11b$13bo2bob2o5b$18b4o3b$21bo!"
	}
}

local function pick_canvas_format()
	local formats = love.graphics.getCanvasFormats()
	if formats.rgba16f then
		return "rgba16f"
	end

	return "normal"
end

local function parse_rows(rows)
	local cells = {}
	local width = 0

	for y, row in ipairs(rows) do
		width = math.max(width, #row)
		for x = 1, #row do
			local cell = row:sub(x, x)
			if cell == "O" or cell == "o" or cell == "*" or cell == "1" then
				cells[#cells + 1] = { x = x - 1, y = y - 1 }
			end
		end
	end

	return cells, width, #rows
end

local function parse_rle(rle)
	local cells = {}
	local x = 0
	local y = 0
	local run = ""
	local max_x = 0
	local max_y = 0

	for i = 1, #rle do
		local char = rle:sub(i, i)

		if char:match("%d") then
			run = run .. char
		elseif char == "b" or char == "o" then
			local count = tonumber(run) or 1
			if char == "o" then
				for offset = 0, count - 1 do
					local cell_x = x + offset
					cells[#cells + 1] = { x = cell_x, y = y }
					max_x = math.max(max_x, cell_x)
					max_y = math.max(max_y, y)
				end
			end

			x = x + count
			run = ""
		elseif char == "$" then
			local count = tonumber(run) or 1
			y = y + count
			x = 0
			run = ""
		elseif char == "!" then
			break
		elseif char ~= " " and char ~= "\n" and char ~= "\r" and char ~= "\t" then
			run = ""
		end
	end

	return cells, max_x + 1, max_y + 1
end

local function prepare_patterns()
	for _, pattern in ipairs(patterns) do
		if not pattern.cells then
			if pattern.rows then
				pattern.cells, pattern.width, pattern.height = parse_rows(pattern.rows)
			else
				pattern.cells, pattern.width, pattern.height = parse_rle(pattern.rle)
			end
		end
	end
end

local function clear_canvas(target)
	love.graphics.setCanvas(target)
	love.graphics.clear(0, 0, 0, 1)
	love.graphics.setCanvas()
end

local function draw_cell(x, y, alive)
	if alive then
		love.graphics.setColor(1, 1, 1, 1)
	else
		love.graphics.setColor(0, 0, 0, 1)
	end

	love.graphics.points(x + 0.5, y + 0.5)
end

local function cell_is_alive(target, x, y)
	local pixel = target:newImageData()
	return pixel:getPixel(x, y) >= 0.5
end

local function reset_timing()
	accumulator = 0
	queued_steps = 0
	generation = 0
end

local function clear_board()
	clear_canvas(canvas)
	reset_timing()
	active_pattern_id = nil
end

local function seed_random_board()
	clear_board()
	love.graphics.setCanvas(canvas)
	for _ = 0, CONWAY_DIM * CONWAY_DIM / 5 do
		local x = math.random(0, CONWAY_DIM - 1)
		local y = math.random(0, CONWAY_DIM - 1)
		draw_cell(x, y, true)
	end
	love.graphics.setCanvas()
	paused = false
end

local function load_pattern(pattern)
	local offset_x = math.floor((CONWAY_DIM - pattern.width) / 2)
	local offset_y = math.floor((CONWAY_DIM - pattern.height) / 2)

	clear_board()
	love.graphics.setCanvas(canvas)
	for _, cell in ipairs(pattern.cells) do
		draw_cell(offset_x + cell.x, offset_y + cell.y, true)
	end
	love.graphics.setCanvas()

	active_pattern_id = pattern.id
	paused = false
end

local function step_simulation()
	generation = generation + 1

	love.graphics.setCanvas(canvas2)
	love.graphics.setShader(myShader)
	love.graphics.draw(canvas)
	love.graphics.setShader()
	love.graphics.setCanvas()

	clear_canvas(canvas)

	love.graphics.setCanvas(canvas)
	love.graphics.draw(canvas2)
	love.graphics.setCanvas()
end

local function change_steps_per_second(delta)
	steps_per_second = math.max(
		MIN_STEPS_PER_SECOND,
		math.min(MAX_STEPS_PER_SECOND, steps_per_second + delta)
	)
end

local function build_pattern_buttons()
	pattern_buttons = {}

	for index, pattern in ipairs(patterns) do
		pattern_buttons[#pattern_buttons + 1] = {
			pattern = pattern,
			x = pattern_panel_x,
			y = pattern_panel_y + 32 + (index - 1) * (BUTTON_HEIGHT + BUTTON_GAP),
			w = SIDE_PANEL_WIDTH,
			h = BUTTON_HEIGHT
		}
	end
end

local function button_at(x, y)
	for _, button in ipairs(pattern_buttons) do
		local within_x = x >= button.x and x <= button.x + button.w
		local within_y = y >= button.y and y <= button.y + button.h
		if within_x and within_y then
			return button
		end
	end

	return nil
end

function compute_scale()
	local width, height = love.graphics.getDimensions()
	local available_width = math.max(
		1,
		width - SIDE_PANEL_WIDTH - UI_PADDING * 3
	)
	local available_height = math.max(1, height - UI_PADDING * 2)

	scale = math.max(1, math.floor(math.min(
		available_width / CONWAY_DIM,
		available_height / CONWAY_DIM
	)))
	board_size = CONWAY_DIM * scale

	info_panel_x = UI_PADDING
	info_panel_y = UI_PADDING
	pattern_panel_x = UI_PADDING
	pattern_panel_y = info_panel_y + CONTROLS_PANEL_HEIGHT + UI_PADDING

	con_pos_x = SIDE_PANEL_WIDTH + UI_PADDING * 2 + math.floor((available_width - board_size) / 2)
	con_pos_y = math.floor((height - board_size) / 2)

	build_pattern_buttons()
end

local function draw_panel(x, y, width, height, title)
	love.graphics.setColor(0.08, 0.1, 0.14, 0.92)
	love.graphics.rectangle("fill", x, y, width, height, 8, 8)

	love.graphics.setColor(0.23, 0.29, 0.39, 1)
	love.graphics.rectangle("line", x, y, width, height, 8, 8)

	love.graphics.setColor(1, 1, 1, 1)
	love.graphics.print(title, x + 10, y + 8)
end

local function draw_pattern_preview(pattern, x, y, width, height)
	local scale_factor = math.min(width / pattern.width, height / pattern.height)
	local preview_width = pattern.width * scale_factor
	local preview_height = pattern.height * scale_factor
	local origin_x = x + (width - preview_width) / 2
	local origin_y = y + (height - preview_height) / 2

	love.graphics.setColor(0.19, 0.24, 0.31, 1)
	love.graphics.rectangle("fill", x, y, width, height, 4, 4)

	love.graphics.setColor(0.91, 0.96, 0.97, 1)
	for _, cell in ipairs(pattern.cells) do
		love.graphics.rectangle(
			"fill",
			origin_x + cell.x * scale_factor,
			origin_y + cell.y * scale_factor,
			math.max(1, scale_factor - 0.3),
			math.max(1, scale_factor - 0.3)
		)
	end
end

local function draw_pattern_buttons()
	local mouse_x, mouse_y = love.mouse.getPosition()

	for _, button in ipairs(pattern_buttons) do
		local hovered = button_at(mouse_x, mouse_y) == button
		local active = active_pattern_id == button.pattern.id

		if active then
			love.graphics.setColor(0.2, 0.42, 0.29, 1)
		elseif hovered then
			love.graphics.setColor(0.2, 0.27, 0.36, 1)
		else
			love.graphics.setColor(0.13, 0.17, 0.23, 1)
		end

		love.graphics.rectangle("fill", button.x, button.y, button.w, button.h, 6, 6)
		love.graphics.setColor(0.31, 0.38, 0.49, 1)
		love.graphics.rectangle("line", button.x, button.y, button.w, button.h, 6, 6)

		draw_pattern_preview(button.pattern, button.x + 8, button.y + 8, 72, button.h - 16)

		love.graphics.setColor(1, 1, 1, 1)
		love.graphics.print(button.pattern.label, button.x + 90, button.y + 13)
	end
end

local function draw_hud()
	draw_panel(info_panel_x, info_panel_y, SIDE_PANEL_WIDTH, CONTROLS_PANEL_HEIGHT, "Controls")

	local lines = {
		"FPS: " .. fps,
		"Gen: " .. generation,
		"Rate: " .. steps_per_second .. " steps/s",
		"",
		"[ ] or up/down: change speed",
		"space: pause",
		"enter: single-step",
		"r: random board",
		"c: clear board",
		"f: fullscreen",
		"q: quit"
	}

	love.graphics.setColor(1, 1, 1, 1)
	love.graphics.printf(
		table.concat(lines, "\n"),
		info_panel_x + 10,
		info_panel_y + 34,
		SIDE_PANEL_WIDTH - 20
	)

	draw_panel(pattern_panel_x, pattern_panel_y, SIDE_PANEL_WIDTH, 32 + #pattern_buttons * (BUTTON_HEIGHT + BUTTON_GAP), "Patterns")
	draw_pattern_buttons()
end

local function draw_board()
	love.graphics.setColor(1, 1, 1, 1)
	love.graphics.draw(canvas, con_pos_x, con_pos_y, 0, scale, scale)

	love.graphics.setColor(0.23, 0.29, 0.39, 1)
	love.graphics.rectangle("line", con_pos_x - 1, con_pos_y - 1, board_size + 2, board_size + 2)
end

function love.load()
	prepare_patterns()
	start_random()

	love.window.setMode(800, 600, { resizable = true, highdpi = true, msaa = 4 })
	love.graphics.setBackgroundColor(0.25, 0.25, 0.25, 1)

	myShader = make_shader()
	myShader:send("res", 1 / CONWAY_DIM)

	local canvas_format = pick_canvas_format()
	canvas = love.graphics.newCanvas(CONWAY_DIM, CONWAY_DIM, {
		format = canvas_format,
		readable = true
	})
	canvas:setFilter("nearest", "nearest")

	canvas2 = love.graphics.newCanvas(CONWAY_DIM, CONWAY_DIM, {
		format = canvas_format,
		readable = true
	})
	canvas2:setFilter("nearest", "nearest")

	compute_scale()
	seed_random_board()
end

function love.resize()
	compute_scale()
end

function love.mousepressed(x, y, button)
	if button ~= 1 then
		return
	end

	local pattern_button = button_at(x, y)
	if pattern_button then
		load_pattern(pattern_button.pattern)
		return
	end

	local can_x = -1
	local can_y = -1
	if x >= con_pos_x and x < con_pos_x + board_size then
		can_x = (x - con_pos_x) / scale
	end
	if y >= con_pos_y and y < con_pos_y + board_size then
		can_y = (y - con_pos_y) / scale
	end

	can_x = math.floor(can_x)
	can_y = math.floor(can_y)

	if can_y > -1 and can_x > -1 then
		local alive = cell_is_alive(canvas, can_x, can_y)
		love.graphics.setCanvas(canvas)
		draw_cell(can_x, can_y, not alive)
		love.graphics.setCanvas()
	end
end

function love.keypressed(key)
	if key == "f" then
		local fullscreen = love.window.getFullscreen()
		love.window.setFullscreen(not fullscreen, "desktop")
	elseif key == "r" then
		seed_random_board()
	elseif key == "q" then
		love.event.quit()
	elseif key == "c" then
		clear_board()
	elseif key == "space" then
		paused = not paused
	elseif key == "return" or key == "kpenter" then
		paused = true
		queued_steps = queued_steps + 1
	elseif key == "[" or key == "-" or key == "down" then
		change_steps_per_second(-1)
	elseif key == "]" or key == "=" or key == "up" then
		change_steps_per_second(1)
	end
end

function love.update(dt)
	fps = love.timer.getFPS()

	if queued_steps > 0 then
		step_simulation()
		queued_steps = queued_steps - 1
		return
	end

	if paused then
		return
	end

	accumulator = math.min(accumulator + dt, MAX_SIMULATION_STEPS_PER_UPDATE / steps_per_second)
	local step_interval = 1 / steps_per_second
	local steps = 0

	while accumulator >= step_interval and steps < MAX_SIMULATION_STEPS_PER_UPDATE do
		step_simulation()
		accumulator = accumulator - step_interval
		steps = steps + 1
	end
end

function love.draw()
	draw_board()
	draw_hud()
end

function start_random()
	math.randomseed(os.time())
	math.random()
	math.random()
	math.random()
end

function make_shader()
	return love.graphics.newShader[[
		extern number res;

	    vec4 effect( vec4 color, Image texture, vec2 texture_coords, vec2 screen_coords ){
	      vec4 pixel;
	      pixel = Texel(texture, texture_coords ); //This is the current pixel color
	      // vec4 pout = vec4(screen_coords.x / love_ScreenSize.x , screen_coords.x / love_ScreenSize.x, screen_coords.x / love_ScreenSize.x, 1.0);
	      vec4 pout;
	      // pout = vec4(sin(texture_coords.x + pixel.r), sin(texture_coords.y + pixel.g), cos(texture_coords.x + pixel.b), 1.0);
	      // pout = color;
	      float x_plus = 0.0;
	      float y_plus = 0.0;
	      float x_minus = 0.0;
	      float y_minus = 0.0;
	      int neighbours = 0;
	      bool alive = pixel.r > 0;

	      if (texture_coords.x + res > 1.0) {
	      	x_plus = res / 2;
	      } else {
	      	x_plus = texture_coords.x + res;
	  	  }

	  	  if (texture_coords.y + res > 1.0) {
	      	y_plus = res / 2;
	      } else {
	      	y_plus = texture_coords.y + res;
	  	  }

	  	  if (texture_coords.x - res < 0.0) {
	      	x_minus = 1.0 - (res / 2);
	      } else {
	      	x_minus = texture_coords.x - res;
	  	  }

	  	  if (texture_coords.y - res < 0.0) {
	      	y_minus = 1.0 - (res / 2);
	      } else {
	      	y_minus = texture_coords.y - res;
	  	  }

	  	  pixel = Texel(texture, vec2(x_minus, y_minus) );
	  	  if (pixel.r > 0) {
	  	  	neighbours += 1;
	  	  }

	  	  pixel = Texel(texture, vec2(texture_coords.x, y_minus) );
	  	  if (pixel.r > 0) {
	  	  	neighbours += 1;
	  	  }

	  	  pixel = Texel(texture, vec2(x_plus, y_minus) );
	  	  if (pixel.r > 0) {
	  	  	neighbours += 1;
	  	  }

	  	  pixel = Texel(texture, vec2(x_minus, texture_coords.y) );
	  	  if (pixel.r > 0) {
	  	  	neighbours += 1;
	  	  }

	  	  pixel = Texel(texture, vec2(x_plus, texture_coords.y) );
	  	  if (pixel.r > 0) {
	  	  	neighbours += 1;
	  	  }

	  	  pixel = Texel(texture, vec2(x_minus, y_plus) );
	  	  if (pixel.r > 0) {
	  	  	neighbours += 1;
	  	  }

	  	  pixel = Texel(texture, vec2(texture_coords.x, y_plus) );
	  	  if (pixel.r > 0) {
	  	  	neighbours += 1;
	  	  }

	  	  pixel = Texel(texture, vec2(x_plus, y_plus) );
	  	  if (pixel.r > 0) {
	  	  	neighbours += 1;
	  	  }

	  	  if (alive) {
	  	  	if (neighbours < 2) {
	  	  		alive = false;
	  	  	} else if (neighbours > 3) {
	  	  		alive = false;
	  	  	}
	  	  } else {
	  	  	if (neighbours == 3) {
	  	  		alive = true;
	  	  	}
	  	  }

	  	  if (alive) {
	  	  	return vec4(1.0, 1.0, 1.0, 1.0);
	  	  }
	      return vec4(0.0, 0.0, 0.0, 1.0);
	    }
	  ]]
end
