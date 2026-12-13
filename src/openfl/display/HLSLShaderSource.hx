package openfl.display;

import lime.graphics.bgfx.BGFX;
import lime.graphics.bgfx.BGFXShaderType;

/**
 * Translates HLSL source for use with Shader's existing uniform and input binding.
 * Name vertex attributes and varyings after their OpenFL counterparts when
 * pairing an HLSL shader with a built-in OpenFL shader stage.
 */
class HLSLShaderSource
{
	public static function fragment(source:String):String
		return BGFX.translateHLSL(BGFXShaderType.FRAGMENT, source);

	public static function vertex(source:String):String
		return BGFX.translateHLSL(BGFXShaderType.VERTEX, source);
}
