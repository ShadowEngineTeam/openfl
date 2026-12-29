package openfl.display._internal;

import openfl.filters.BitmapFilterShader;

/** Takes one channel of a pixel from another bitmap, for BitmapData.copyChannel. **/
@SuppressWarnings("checkstyle:FieldDocComment")
class ChannelShader extends BitmapFilterShader
{
	@:glFragmentSource("#pragma header

		uniform sampler2D uSource;
		uniform vec4 uDest;
		uniform vec4 uFrom;
		uniform vec4 uSourceChannel;
		uniform vec4 uDestChannel;

		void main(void) {

			vec4 pixel = texture2D(openfl_Texture, openfl_TextureCoordv);
			vec2 point = openfl_TextureCoordv * openfl_TextureSize;

			if (point.x > uDest.x && point.y > uDest.y && point.x < uDest.z && point.y < uDest.w) {

				vec4 source = texture2D(uSource, (point - uDest.xy + uFrom.xy) / uFrom.zw);
				if (source.a > 0.0) source.rgb = source.rgb / source.a;
				if (pixel.a > 0.0) pixel.rgb = pixel.rgb / pixel.a;

				float value = dot(source, uSourceChannel);
				pixel = pixel * (vec4(1.0, 1.0, 1.0, 1.0) - uDestChannel) + uDestChannel * value;
				pixel.rgb = pixel.rgb * pixel.a;

			}

			gl_FragColor = pixel;

		}
	")
	public function new()
	{
		super();
	}
}

/** Copies pixels through the alpha of a third bitmap, for BitmapData.copyPixels. **/
@SuppressWarnings("checkstyle:FieldDocComment")
class AlphaCopyShader extends BitmapFilterShader
{
	@:glFragmentSource("#pragma header

		uniform sampler2D uSource;
		uniform sampler2D uAlpha;
		uniform vec4 uDest;
		uniform vec4 uFrom;
		uniform vec4 uAlphaFrom;
		uniform float uMerge;

		void main(void) {

			vec4 pixel = texture2D(openfl_Texture, openfl_TextureCoordv);
			vec2 point = openfl_TextureCoordv * openfl_TextureSize;

			if (point.x > uDest.x && point.y > uDest.y && point.x < uDest.z && point.y < uDest.w) {

				vec4 source = texture2D(uSource, (point - uDest.xy + uFrom.xy) / uFrom.zw);
				source = source * texture2D(uAlpha, (point - uDest.xy + uAlphaFrom.xy) / uAlphaFrom.zw).a;
				pixel = source + pixel * (1.0 - source.a) * uMerge;

			}

			gl_FragColor = pixel;

		}
	")
	public function new()
	{
		super();
	}
}

/** Turns one color into another. **/
@SuppressWarnings("checkstyle:FieldDocComment")
class ReplaceColorShader extends BitmapFilterShader
{
	@:glFragmentSource("#pragma header

		uniform vec4 uDest;
		uniform vec4 uColor;
		uniform vec4 uNewColor;

		void main(void) {

			vec4 pixel = texture2D(openfl_Texture, openfl_TextureCoordv);
			vec2 point = openfl_TextureCoordv * openfl_TextureSize;
			vec4 difference = abs(pixel - uColor);

			if (point.x > uDest.x && point.y > uDest.y && point.x < uDest.z && point.y < uDest.w
				&& max(max(difference.r, difference.g), max(difference.b, difference.a)) < 0.003) pixel = uNewColor;

			gl_FragColor = pixel;

		}
	")
	public function new()
	{
		super();
	}
}

/** Applies a color transform inside of a rectangle, for BitmapData.colorTransform. **/
@SuppressWarnings("checkstyle:FieldDocComment")
class ColorTransformShader extends BitmapFilterShader
{
	@:glFragmentSource("#pragma header

		uniform vec4 uDest;
		uniform vec4 uMultiplier;
		uniform vec4 uOffset;

		void main(void) {

			vec4 pixel = texture2D(openfl_Texture, openfl_TextureCoordv);
			vec2 point = openfl_TextureCoordv * openfl_TextureSize;

			if (point.x > uDest.x && point.y > uDest.y && point.x < uDest.z && point.y < uDest.w) {

				if (pixel.a > 0.0) pixel.rgb = pixel.rgb / pixel.a;
				pixel = clamp(pixel * uMultiplier + uOffset, 0.0, 1.0);
				pixel.rgb = pixel.rgb * pixel.a;

			}

			gl_FragColor = pixel;

		}
	")
	public function new()
	{
		super();
	}
}
