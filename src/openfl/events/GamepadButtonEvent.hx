package openfl.events;

import lime.ui.Gamepad;
import lime.ui.GamepadButton;

/**
	A GamepadButtonEvent is dispatched when a gamepad button is pressed or released.
**/
@:final class GamepadButtonEvent extends Event
{
	/**
		Dispatched when a gamepad button is pressed.
	**/
	public static inline var BUTTON_DOWN:EventType<GamepadButtonEvent> = "gamepadButtonDown";

	/**
		Dispatched when a gamepad button is released.
	**/
	public static inline var BUTTON_UP:EventType<GamepadButtonEvent> = "gamepadButtonUp";

	/**
		The gamepad that generated the event.
	**/
	public var gamepad(default, null):Gamepad;

	/**
		The button that generated the event.
	**/
	public var button(default, null):GamepadButton;

	public function new(type:String, bubbles:Bool = true, cancelable:Bool = false, gamepad:Gamepad = null, button:GamepadButton = 0)
	{
		super(type, bubbles, cancelable);

		this.gamepad = gamepad;
		this.button = button;
	}

	public override function clone():GamepadButtonEvent
	{
		var event = new GamepadButtonEvent(type, bubbles, cancelable, gamepad, button);
		event.target = target;
		event.currentTarget = currentTarget;
		event.eventPhase = eventPhase;
		return event;
	}

	public override function toString():String
	{
		return __formatToString("GamepadButtonEvent", ["type", "bubbles", "cancelable", "gamepad", "button"]);
	}

	@:noCompletion private override function __init():Void
	{
		super.__init();
		bubbles = true;
		gamepad = null;
		button = 0;
	}
}
