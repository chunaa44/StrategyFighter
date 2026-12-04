extends CanvasLayer

const RULES = """[color=#f2bf33]GOAL[/color]
Bring the other fighter's HP to 0.

[color=#f2bf33]EVERY TURN[/color]
1. Each player picks an action and an aim direction on the wheel.
2. Both picks play out at the same time, one tick at a time.
3. When your fighter is free you pick again. A fighter in the middle of a move keeps playing it.

[color=#f2bf33]ACTIONS[/color]
Move: step 1 tile in the aimed direction.
Dash: slide 2 tiles after a short wind-up.
Jab: quick, weak hit that reaches 2 tiles.
Lunge: slide and heavy hit. Every tile slid adds a tick of recovery, so lunging from close is safer.
Block: guards 3 sides right away, attackers hurt themselves.
Grab: ignores Block, loses to a strike on the same tick.
Hold: keep doing what you are doing.
Dash and Lunge look the same until they land.
Hover over a button for exact numbers.

[color=#f2bf33]STORM[/color]
Tiles tinted red hurt whoever stands on them. The safe area keeps shrinking.

[color=#f2bf33]COLORS ON THE BOARD[/color]
[color=#ff4033]Red[/color] attack   [color=#ffa61a]Orange[/color] grab   [color=#4dccff]Blue[/color] move or block
White flash: hit   Grey outline: miss
Blinking Stun: the fighter was hit and cannot act.
Blinking Recov: the fighter is finishing an action and cannot act yet."""

@onready var rules_label = $Center/Card/Box/RulesLabel
@onready var close_button = $Center/Card/Box/CloseButton


func _ready():
	visible = false
	rules_label.text = RULES
	close_button.pressed.connect(close)


func open():
	visible = true


func close():
	visible = false
