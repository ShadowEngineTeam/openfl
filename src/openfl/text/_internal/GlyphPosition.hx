package openfl.text._internal;

import lime.math.Vector2;
import lime.text.Glyph;
import openfl.text.Font;

@SuppressWarnings("checkstyle:FieldDocComment")
class GlyphPosition
{
	public var advance:Vector2;
	public var glyph:Glyph;
	public var offset:Vector2;

	/**
		The fallback font the glyph is from, or null if it is from the font of the text.
	**/
	public var font:Font;

	public function new(glyph:Glyph, advance:Vector2, offset:Vector2 = null)
	{
		this.glyph = glyph;
		this.advance = advance;

		if (offset != null)
		{
			this.offset = offset;
		}
		else
		{
			this.offset = new Vector2();
		}
	}
}
