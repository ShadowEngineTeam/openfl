package openfl.display._internal;

import lime.utils.Float32Array;
import openfl.display.BitmapData;
import openfl.display.Context3DRenderer;
import openfl.display.Graphics;
import openfl.display._internal.NanoVGCanvas.NanoVGSource;
import openfl.geom.Matrix;
import openfl.geom.Rectangle;
import openfl.text.Font;
import openfl.text.TextField;
import openfl.text._internal.GlyphPosition;
import openfl.text._internal.TextEngine;

@:access(openfl.display.DisplayObjectRenderer)
@:access(openfl.display.Context3DRenderer)
@:access(openfl.display.BitmapData)
@:access(openfl.display.Graphics)
@:access(openfl.geom.Matrix)
@:access(openfl.text.TextField)
@SuppressWarnings("checkstyle:FieldDocComment")
class NanoVGTextField
{
	private static var glyphData:Float32Array = new Float32Array(3 * 64);

	/**
		Draws the glyphs from start to end, each with the font it is from. x and y are where the first of all positions is.
	**/
	private static function drawGlyphs(canvas:NanoVGCanvas, positions:Array<GlyphPosition>, start:Int, end:Int, font:Font, size:Int, aliased:Bool,
			color:Int, x:Float, y:Float):Void
	{
		if (glyphData.length < positions.length * 3)
		{
			glyphData = new Float32Array(positions.length * 6);
		}

		var count = 0;
		var currentFont = font;

		for (i in 0...(end < positions.length ? end : positions.length))
		{
			var position = positions[i];
			if (position == null) continue;

			if (i >= start && position.glyph != 0)
			{
				var glyphFont:Font = position.font != null ? position.font : font;

				if (glyphFont != currentFont)
				{
					canvas.glyphs(currentFont, size, aliased, color, glyphData, count);
					currentFont = glyphFont;
					count = 0;
				}

				glyphData[count * 3] = position.glyph;
				glyphData[count * 3 + 1] = x + position.offset.x;
				glyphData[count * 3 + 2] = y - position.offset.y;
				count++;
			}

			x += position.advance.x;
			y -= position.advance.y;
		}

		canvas.glyphs(currentFont, size, aliased, color, glyphData, count);
	}

	public static function render(textField:TextField, renderer:Context3DRenderer):Void
	{
		var textEngine = textField.__textEngine;
		// textBounds maximizes rendering efficiency by clipping the rectangle to a minimal size containing only the text. Measurements
		// will always be smaller than bounds.
		var useTextBounds = !(textEngine.background || textEngine.border);
		var bounds = useTextBounds ? textEngine.textBounds : textEngine.bounds;
		var graphics = textField.__graphics;
		var cursorOffsetX = 0.0;

		if (textField.__dirty)
		{
			textField.__updateLayout();

			if (graphics.__bounds == null)
			{
				graphics.__bounds = new Rectangle();
			}
			// There might be a better way of handling this!
			if (textField.text.length == 0)
			{
				var boundsWidth = textEngine.bounds.width - 4;
				var align = textField.defaultTextFormat.align;
				cursorOffsetX = (align == LEFT) ? 0 : (align == RIGHT) ? boundsWidth : boundsWidth / 2;
				switch (align)
				{
					case LEFT:
						cursorOffsetX += textField.defaultTextFormat.leftMargin;
						cursorOffsetX += textField.defaultTextFormat.indent;
						cursorOffsetX += textField.defaultTextFormat.blockIndent;
					case RIGHT:
						cursorOffsetX -= textField.defaultTextFormat.rightMargin;
					case CENTER:
						cursorOffsetX += (textField.defaultTextFormat.leftMargin / 2);
						cursorOffsetX -= (textField.defaultTextFormat.rightMargin / 2);
						cursorOffsetX += textField.defaultTextFormat.indent;
						cursorOffsetX += textField.defaultTextFormat.blockIndent;
					case START:
						// not supported?
					case JUSTIFY:
						cursorOffsetX += textField.defaultTextFormat.leftMargin;
						cursorOffsetX += textField.defaultTextFormat.indent;
						cursorOffsetX += textField.defaultTextFormat.blockIndent;
					case END:
						// not supported in Textfield yet?
				}
				if (useTextBounds)
				{
					bounds.y = textEngine.bounds.y;
					bounds.x = cursorOffsetX;
				}
			}

			graphics.__bounds.copyFrom(bounds);

			// graphics.__bounds.x += textField.__offsetX;
			// graphics.__bounds.y += textField.__offsetY;
		}

		#if (openfl_disable_hdpi || openfl_disable_hdpi_textfield)
		var pixelRatio = 1;
		#else
		var pixelRatio = renderer.__pixelRatio;
		#end

		if (graphics.__bitmapScaleX != pixelRatio || graphics.__bitmapScaleY != pixelRatio)
		{
			// the TextField might have rendered in a context that requires a
			// different pixel ratio than normal, such as when drawing to
			// BitmapData.
			graphics.__softwareDirty = true;
		}

		graphics.__update(Matrix.__identity, pixelRatio);

		var width = Math.round(graphics.__width * pixelRatio);
		var height = Math.round(graphics.__height * pixelRatio);

		var renderable = (textEngine.border || textEngine.background || textEngine.text != null);
		var needsUpscaling = false;

		if (graphics.__bitmap != null)
		{
			if (graphics.__softwareDirty && (width > graphics.__bitmap.width || height > graphics.__bitmap.height))
			{
				needsUpscaling = true;
			}

			if (!renderable || needsUpscaling || width <= 0 || height <= 0)
			{
				graphics.__disposeBitmap();
				graphics.__visible = false;
			}
		}

		if (width <= 0
			|| height <= 0
			|| (!textField.__dirty && !graphics.__softwareDirty && (!graphics.__visible || graphics.__bitmap != null))
			|| !renderable)
		{
			textField.__dirty = false;
			return;
		}

		var context = renderer.__context3D;

		if (graphics.__bitmap == null)
		{
			var bitmapWidth = needsUpscaling ? Std.int(width * 1.25) : width;
			var bitmapHeight = needsUpscaling ? Std.int(height * 1.25) : height;

			if (Graphics.maxTextureWidth != null && bitmapWidth > Graphics.maxTextureWidth)
			{
				bitmapWidth = Graphics.maxTextureWidth;
			}

			if (Graphics.maxTextureHeight != null && bitmapHeight > Graphics.maxTextureHeight)
			{
				bitmapHeight = Graphics.maxTextureHeight;
			}

			graphics.__bitmap = BitmapData.fromTexture(context.createRectangleTexture(bitmapWidth, bitmapHeight, BGRA, true), false);
			graphics.__visible = true;
			graphics.__managed = true;
		}

		var canvas = new NanoVGCanvas();
		if (!canvas.begin(context, graphics.__bitmap.__texture, false)) return;

		graphics.__bitmapScaleX = pixelRatio;
		graphics.__bitmapScaleY = pixelRatio;

		var aliased = textEngine.antiAliasType == ADVANCED && textEngine.sharpness == 400;

		var matrix = Matrix.__pool.get();
		matrix.copyFrom(graphics.__renderTransform);
		matrix.scale(pixelRatio, pixelRatio);

		canvas.setMatrix(matrix);

		Matrix.__pool.release(matrix);

		if (textEngine.background)
		{
			fillRect(canvas, 0, 0, bounds.width, bounds.height, textEngine.backgroundColor);
		}

		if (textEngine.border)
		{
			canvas.newPath();
			canvas.rectangle(0.5, 0.5, Std.int(bounds.width - 1), Std.int(bounds.height - 1));
			canvas.lineWidth = 1;
			canvas.stroke(NanoVGSource.fromColor(textEngine.borderColor));
		}

		if (textEngine.text != null && textEngine.text != "")
		{
			canvas.clipRect(0, 0, bounds.width - (textField.border ? 1 : 0), bounds.height - (textField.border ? 1 : 0));

			var text = textEngine.text;

			var scrollX = -textField.scrollH;
			var scrollY = 0.0;

			for (i in 0...textField.scrollV - 1)
			{
				scrollY -= textEngine.lineHeights[i];
			}

			var color:Int;
			var font:Font;
			var size:Int;
			var advance:Float;

			for (group in textEngine.layoutGroups)
			{
				if (group.lineIndex < textField.scrollV - 1) continue;
				if (group.lineIndex > textEngine.bottomScrollV - 1) break;

				color = group.format.color;
				font = TextEngine.getFontInstance(group.format);

				if (font != null && group.format.size != null)
				{
					size = Std.int(group.format.size);

					var x:Float = group.offsetX + scrollX - bounds.x;
					var y:Float = group.offsetY + group.ascent + scrollY - bounds.y;

					drawGlyphs(canvas, group.positions, 0, group.positions.length, font, size, aliased, color, x, y);

					if (textField.__caretIndex > -1 && textEngine.selectable)
					{
						if (textField.__selectionIndex == textField.__caretIndex)
						{
							if (textField.__showCursor
								&& group.startIndex <= textField.__caretIndex
								&& group.endIndex >= textField.__caretIndex)
							{
								advance = 0.0;

								for (i in 0...(textField.__caretIndex - group.startIndex))
								{
									if (group.positions.length <= i) break;
									advance += group.getAdvance(i);
								}

								var scrollY = 0.0;

								for (i in textField.scrollV...(group.lineIndex + 1))
								{
									scrollY += textEngine.lineHeights[i - 1];
								}

								fillRect(canvas, Math.floor(group.offsetX + advance) - textField.scrollH - bounds.x, scrollY + 2.5 - bounds.y, 1,
									TextEngine.getFormatHeight(textField.defaultTextFormat) - 3.5, color);
							}
						}
						else if ((group.startIndex <= textField.__caretIndex && group.endIndex >= textField.__caretIndex)
							|| (group.startIndex <= textField.__selectionIndex && group.endIndex >= textField.__selectionIndex)
							|| (group.startIndex > textField.__caretIndex && group.endIndex < textField.__selectionIndex)
							|| (group.startIndex > textField.__selectionIndex && group.endIndex < textField.__caretIndex))
						{
							var selectionStart = Std.int(Math.min(textField.__selectionIndex, textField.__caretIndex));
							var selectionEnd = Std.int(Math.max(textField.__selectionIndex, textField.__caretIndex));

							if (group.startIndex > selectionStart)
							{
								selectionStart = group.startIndex;
							}

							if (group.endIndex < selectionEnd)
							{
								selectionEnd = group.endIndex;
							}

							var start:Rectangle;
							var end:Rectangle;

							start = textField.getCharBoundaries(selectionStart);

							if (selectionEnd >= group.endIndex)
							{
								end = textField.getCharBoundaries(group.endIndex - 1);

								if (end != null)
								{
									end.x += end.width + 2;
								}
							}
							else
							{
								end = textField.getCharBoundaries(selectionEnd);
							}

							if (start != null && end != null)
							{
								fillRect(canvas, scrollX + start.x - bounds.x, start.y + scrollY, end.x - start.x, group.height, 0);

								selectionStart -= group.startIndex;
								selectionEnd -= group.startIndex;

								drawGlyphs(canvas, group.positions, selectionStart, selectionEnd, font, size, aliased, 0xFFFFFF, x, y);
							}
						}
					}

					if (group.format.underline)
					{
						var underlineThickness:Float;
						if (font != null && font.underlineThickness != 0.0)
						{
							underlineThickness = (font.underlineThickness / font.unitsPerEM) * group.format.size;
						}
						else
						{
							underlineThickness = Math.max(1.0, 0.05 * group.format.size);
						}

						var underlinePosition:Float;
						if (font != null && font.underlinePosition != 0.0)
						{
							underlinePosition = -(font.underlinePosition / font.unitsPerEM) * group.format.size;
						}
						else
						{
							underlinePosition = Math.floor(group.ascent * 0.185) + 0.5;
						}

						var x = group.offsetX + scrollX - bounds.x;
						var y = group.offsetY + scrollY + group.ascent - bounds.y + underlinePosition;
						fillRect(canvas, x, y - underlineThickness / 2, group.width, underlineThickness, color);
					}

					if (group.format.strikethrough)
					{
						var strikethroughThickness:Float;
						if (font != null && font.strikethroughThickness != 0.0)
						{
							strikethroughThickness = (font.strikethroughThickness / font.unitsPerEM) * group.format.size;
						}
						else
						{
							strikethroughThickness = Math.max(1.0, 0.05 * group.format.size);
						}
						var strikethroughPosition:Float;
						if (font != null && font.strikethroughPosition != 0.0)
						{
							strikethroughPosition = -(font.strikethroughPosition / font.unitsPerEM) * group.format.size;
						}
						else
						{
							strikethroughPosition = -group.ascent / 3.0;
						}

						var x = group.offsetX + scrollX - bounds.x;
						var y = group.offsetY + scrollY + group.ascent - bounds.y + strikethroughPosition;
						fillRect(canvas, x, y - strikethroughThickness / 2, group.width, strikethroughThickness, color);
					}
				}
			}
		}
		else if (textField.__caretIndex > -1 && textEngine.selectable && textField.__showCursor)
		{
			var scrollX = -textField.scrollH + (useTextBounds ? 0 : cursorOffsetX);
			var scrollY = 0.0;

			for (i in 0...textField.scrollV - 1)
			{
				scrollY += textEngine.lineHeights[i];
			}

			fillRect(canvas, scrollX + 2, scrollY + 2.5, 1, TextEngine.getFormatHeight(textField.defaultTextFormat) - 3.5,
				textField.defaultTextFormat.color);
		}

		canvas.end();
		textField.__dirty = false;
		graphics.__softwareDirty = false;
		graphics.__dirty = false;
	}

	private static function fillRect(canvas:NanoVGCanvas, x:Float, y:Float, width:Float, height:Float, color:Int):Void
	{
		canvas.newPath();
		canvas.rectangle(x, y, width, height);
		canvas.fill(NanoVGSource.fromColor(color));
	}
}
