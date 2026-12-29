package openfl.display._internal;

import lime.graphics.nanovg.NVGLineCap;
import openfl.Vector;
import openfl.display.BitmapData;
import openfl.display.Context3DRenderer;
import openfl.display.GradientType;
import openfl.display.Graphics;
import openfl.display._internal.DrawCommandBuffer;
import openfl.display._internal.DrawCommandReader;
import openfl.display._internal.NanoVGCanvas.NanoVGGradient;
import openfl.display._internal.NanoVGCanvas.NanoVGSource;
import openfl.display3D.Context3D;
import openfl.geom.Matrix;
import openfl.geom.Rectangle;

@:access(openfl.display.DisplayObject)
@:access(openfl.display.DisplayObjectRenderer)
@:access(openfl.display.BitmapData)
@:access(openfl.display.Graphics)
@:access(openfl.geom.Matrix)
@:access(openfl.geom.Rectangle)
@SuppressWarnings("checkstyle:FieldDocComment")
class NanoVGGraphics
{
	@:noCompletion private static var SIN45:Float = 0.70710678118654752440084436210485;
	@:noCompletion private static var TAN22:Float = 0.4142135623730950488016887242097;
	@:noCompletion private static var allowSmoothing:Bool;
	@:noCompletion private static var bitmapRepeat:Bool;
	@:noCompletion private static var bounds:Rectangle;
	@:noCompletion private static var canvas:NanoVGCanvas;
	@:noCompletion private static var renderOrHitTestReader:DrawCommandReader = new DrawCommandReader(null);
	@:noCompletion private static var playCommandsReader:DrawCommandReader = new DrawCommandReader(null);
	@:noCompletion private static var fillCommands:DrawCommandBuffer = new DrawCommandBuffer();
	@:noCompletion private static var fillSource:NanoVGSource;
	@:noCompletion private static var bitmapFill:BitmapData;
	@:noCompletion private static var bitmapFillMatrix:Matrix;
	@:noCompletion private static var fillScale9Bounds:Scale9GridBounds;
	@:noCompletion private static var graphics:Graphics;
	@:noCompletion private static var hasFill:Bool;
	@:noCompletion private static var hasStroke:Bool;
	@:noCompletion private static var hitTesting:Bool;
	@:noCompletion private static var strokeCommands:DrawCommandBuffer = new DrawCommandBuffer();
	@:noCompletion private static var strokeSource:NanoVGSource;
	@:noCompletion private static var bitmapStroke:BitmapData;
	@:noCompletion private static var bitmapStrokeMatrix:Matrix;
	@:noCompletion private static var strokeScale9Bounds:Scale9GridBounds;
	@:noCompletion private static var worldAlpha:Float;

	@:noCompletion private static function closePath(strokeBefore:Bool = false):Void
	{
		if (strokeSource == null)
		{
			return;
		}

		if (!strokeBefore)
		{
			canvas.closePath();
		}

		strokePath();

		if (strokeBefore)
		{
			canvas.closePath();
		}

		if (!hitTesting) canvas.newPath();
	}

	// A path is drawn at an offset, what it is drawn with is where the shape is
	@:noCompletion private static function strokePath():Void
	{
		if (hitTesting) return;

		var scale9Grid:Rectangle = graphics.__owner.__scale9Grid;
		var hasScale9Grid = scale9Grid != null && !graphics.__owner.__isMask && graphics.__worldTransform.b == 0 && graphics.__worldTransform.c == 0;

		if (bitmapStroke != null)
		{
			var matrix = bitmapStrokeMatrix != null ? bitmapStrokeMatrix.clone() : new Matrix();

			if (hasScale9Grid && strokeScale9Bounds != null)
			{
				var scaleX = strokeScale9Bounds.getScaleX();
				var scaleY = strokeScale9Bounds.getScaleY();
				if (scaleX > 0.0 && scaleY > 0.0)
				{
					matrix.scale(scaleX, scaleY);
				}
			}

			strokeSource.matrix = matrix;
		}

		// The width of a line is not to change with the offset, so only what it is drawn with is moved
		if (strokeSource.matrix != null)
		{
			var tx = strokeSource.matrix.tx, ty = strokeSource.matrix.ty;
			strokeSource.matrix.tx -= bounds.x;
			strokeSource.matrix.ty -= bounds.y;
			canvas.stroke(strokeSource);
			strokeSource.matrix.tx = tx;
			strokeSource.matrix.ty = ty;
		}
		else
		{
			canvas.stroke(strokeSource);
		}
	}

	@:noCompletion private static function createGradientSource(type:GradientType, colors:Array<Int>, alphas:Array<Float>, ratios:Array<Int>, matrix:Matrix,
			focalPointRatio:Float):NanoVGSource
	{
		var source = new NanoVGSource();
		source.gradient = createGradient(type, colors, alphas, ratios, focalPointRatio);
		source.matrix = matrix != null ? matrix.clone() : new Matrix();

		var scale9Grid:Rectangle = graphics.__owner.__scale9Grid;
		var hasScale9Grid = scale9Grid != null && !graphics.__owner.__isMask && graphics.__worldTransform.b == 0 && graphics.__worldTransform.c == 0;

		if (hasScale9Grid)
		{
			// Where the center and the ends of both axes go
			var m = source.matrix;
			var half = 819.2;
			var x = toScale9Position(m.tx, scale9Grid.x, scale9Grid.width, bounds.width, graphics.__owner.scaleX);
			var y = toScale9Position(m.ty, scale9Grid.y, scale9Grid.height, bounds.height, graphics.__owner.scaleY);

			m.a = (toScale9Position(m.tx + m.a * half, scale9Grid.x, scale9Grid.width, bounds.width, graphics.__owner.scaleX) - x) / half;
			m.b = (toScale9Position(m.ty + m.b * half, scale9Grid.y, scale9Grid.height, bounds.height, graphics.__owner.scaleY) - y) / half;
			m.c = (toScale9Position(m.tx + m.c * half, scale9Grid.x, scale9Grid.width, bounds.width, graphics.__owner.scaleX) - x) / half;
			m.d = (toScale9Position(m.ty + m.d * half, scale9Grid.y, scale9Grid.height, bounds.height, graphics.__owner.scaleY) - y) / half;
			m.tx = x;
			m.ty = y;
		}

		return source;
	}

	@:noCompletion private static function createGradient(type:GradientType, colors:Array<Int>, alphas:Array<Float>, ratios:Array<Int>,
			focalPointRatio:Float):NanoVGGradient
	{
		return new NanoVGGradient(type == RADIAL, colors, alphas, ratios, focalPointRatio);
	}

	@:noCompletion private static function prepareGradients(context:Context3D):Void
	{
		var data = renderOrHitTestReader;
		data.reset();
		data.buffer = graphics.__commands;

		for (type in graphics.__commands.types)
		{
			switch (type)
			{
				case BEGIN_GRADIENT_FILL:
					var c = data.readBeginGradientFill();
					NanoVGCanvas.prepareGradient(context, createGradient(c.type, c.colors, c.alphas, c.ratios, c.focalPointRatio));

				case LINE_GRADIENT_STYLE:
					var c = data.readLineGradientStyle();
					NanoVGCanvas.prepareGradient(context, createGradient(c.type, c.colors, c.alphas, c.ratios, c.focalPointRatio));

				default:
					data.skip(type);
			}
		}

		data.destroy();
	}

	@:noCompletion private static function drawRoundRect(x:Float, y:Float, width:Float, height:Float, ellipseWidth:Float, ellipseHeight:Null<Float>,
			?scale9Grid:Rectangle, ?scale9UnscaledWidth:Float, ?scale9UnscaledHeight:Float, ?scaleX:Float, ?scaleY:Float):Void
	{
		if (ellipseHeight == null) ellipseHeight = ellipseWidth;

		ellipseWidth *= 0.5;
		ellipseHeight *= 0.5;

		if (ellipseWidth > width / 2) ellipseWidth = width / 2;
		if (ellipseHeight > height / 2) ellipseHeight = height / 2;
		if (scale9Grid != null)
		{
			var scaledLeft = toScale9Position(x, scale9Grid.x, scale9Grid.width, scale9UnscaledWidth, scaleX);
			var scaledTop = toScale9Position(y, scale9Grid.y, scale9Grid.height, scale9UnscaledHeight, scaleY);
			var scaledRight = toScale9Position(x + width, scale9Grid.x, scale9Grid.width, scale9UnscaledWidth, scaleX);
			var scaledBottom = toScale9Position(y + height, scale9Grid.y, scale9Grid.height, scale9UnscaledHeight, scaleY);

			if ((fillScale9Bounds != null && bitmapFill != null) || (strokeScale9Bounds != null && bitmapStroke != null))
			{
				applyScale9GridUnscaledX(x);
				applyScale9GridUnscaledY(y);
				applyScale9GridUnscaledX(x + width);
				applyScale9GridUnscaledY(y + height);
				applyScale9GridScaledX(scaledLeft);
				applyScale9GridScaledY(scaledTop);
				applyScale9GridScaledX(scaledRight);
				applyScale9GridScaledY(scaledBottom);
			}

			var scaledLeftX = toScale9Position(x + ellipseWidth, scale9Grid.x, scale9Grid.width, scale9UnscaledWidth, scaleX);
			var scaledTopY = toScale9Position(y + ellipseHeight, scale9Grid.y, scale9Grid.height, scale9UnscaledHeight, scaleY);

			var scaledRightX = toScale9Position(x + width - ellipseWidth, scale9Grid.x, scale9Grid.width, scale9UnscaledWidth, scaleX);
			var scaledBottomY = toScale9Position(y + height - ellipseHeight, scale9Grid.y, scale9Grid.height, scale9UnscaledHeight, scaleY);

			canvas.moveTo(scaledLeftX, scaledTop);
			canvas.lineTo(scaledRightX, scaledTop);
			canvas.quadraticCurveTo(scaledRight, scaledTop, scaledRight, scaledTopY);
			canvas.lineTo(scaledRight, scaledBottomY);
			canvas.quadraticCurveTo(scaledRight, scaledBottom, scaledRightX, scaledBottom);
			canvas.lineTo(scaledLeftX, scaledBottom);
			canvas.quadraticCurveTo(scaledLeft, scaledBottom, scaledLeft, scaledBottomY);
			canvas.lineTo(scaledLeft, scaledTopY);
			canvas.quadraticCurveTo(scaledLeft, scaledTop, scaledLeftX, scaledTop);
		}
		else
		{
			var xe = x + width,
				ye = y + height,
				cx1 = -ellipseWidth + (ellipseWidth * SIN45),
				cx2 = -ellipseWidth + (ellipseWidth * TAN22),
				cy1 = -ellipseHeight + (ellipseHeight * SIN45),
				cy2 = -ellipseHeight + (ellipseHeight * TAN22);

			canvas.moveTo(xe, ye - ellipseHeight);
			canvas.quadraticCurveTo(xe, ye + cy2, xe + cx1, ye + cy1);
			canvas.quadraticCurveTo(xe + cx2, ye, xe - ellipseWidth, ye);
			canvas.lineTo(x + ellipseWidth, ye);
			canvas.quadraticCurveTo(x - cx2, ye, x - cx1, ye + cy1);
			canvas.quadraticCurveTo(x, ye + cy2, x, ye - ellipseHeight);
			canvas.lineTo(x, y + ellipseHeight);
			canvas.quadraticCurveTo(x, y - cy2, x - cx1, y - cy1);
			canvas.quadraticCurveTo(x - cx2, y, x + ellipseWidth, y);
			canvas.lineTo(xe - ellipseWidth, y);
			canvas.quadraticCurveTo(xe + cx2, y, xe + cx1, y - cy1);
			canvas.quadraticCurveTo(xe, y - cy2, xe, y + ellipseHeight);
			canvas.lineTo(xe, ye - ellipseHeight);
		}
	}

	@:noCompletion private static function endFill():Void
	{
		canvas.newPath();
		playCommands(fillCommands, false);
		fillCommands.clear();
	}

	@:noCompletion private static function endStroke():Void
	{
		canvas.newPath();
		playCommands(strokeCommands, true);
		canvas.closePath();
		strokeCommands.clear();
	}

	@:noCompletion private static function toScale9Position(pos:Float, scale9Start:Float, scale9Center:Float, unscaledSize:Float, scale:Float):Float
	{
		if (scale <= 0.0)
		{
			// doesn't render if scaled with negative value
			return 0.0;
		}
		var scale9End = unscaledSize - scale9Center - scale9Start;
		var size = unscaledSize * scale;
		var center = size - scale9Start - scale9End;
		if (pos <= scale9Start)
		{
			// start region
			if (center < 0.0)
			{
				return pos * (scale9Start + scale9End + center) / (scale9Start + scale9End);
			}
			return pos;
		}
		if (pos >= (scale9Start + scale9Center))
		{
			// end region
			if (center < 0.0)
			{
				return (scale9Start + (pos - scale9Start - scale9Center)) * (scale9Start + scale9End + center) / (scale9Start + scale9End);
			}
			return scale9Start + center + (pos - scale9Start - scale9Center);
		}
		// center region
		if (center < 0.0)
		{
			return scale9Start * (scale9Start + scale9End + center) / (scale9Start + scale9End);
		}
		return scale9Start + center * (pos - scale9Start) / scale9Center;
	}

	@:noCompletion private static function applyScale9GridUnscaledX(x:Float):Void
	{
		if (fillScale9Bounds != null && bitmapFill != null)
		{
			fillScale9Bounds.applyUnscaledX(x);
		}
		if (strokeScale9Bounds != null && bitmapStroke != null)
		{
			strokeScale9Bounds.applyUnscaledX(x);
		}
	}

	@:noCompletion private static function applyScale9GridUnscaledY(y:Float):Void
	{
		if (fillScale9Bounds != null && bitmapFill != null)
		{
			fillScale9Bounds.applyUnscaledY(y);
		}
		if (strokeScale9Bounds != null && bitmapStroke != null)
		{
			strokeScale9Bounds.applyUnscaledY(y);
		}
	}

	@:noCompletion private static function applyScale9GridScaledX(x:Float):Void
	{
		if (fillScale9Bounds != null && bitmapFill != null)
		{
			fillScale9Bounds.applyScaledX(x);
		}
		if (strokeScale9Bounds != null && bitmapStroke != null)
		{
			strokeScale9Bounds.applyScaledX(x);
		}
	}

	@:noCompletion private static function applyScale9GridScaledY(y:Float):Void
	{
		if (fillScale9Bounds != null && bitmapFill != null)
		{
			fillScale9Bounds.applyScaledY(y);
		}
		if (strokeScale9Bounds != null && bitmapStroke != null)
		{
			strokeScale9Bounds.applyScaledY(y);
		}
	}

	public static function hitTest(graphics:Graphics, x:Float, y:Float):Bool
	{
		NanoVGGraphics.graphics = graphics;
		bounds = graphics.__bounds;

		if (graphics.__commands.length == 0 || bounds == null || bounds.width == 0 || bounds.height == 0 || !bounds.contains(x, y))
		{
			NanoVGGraphics.graphics = null;
			return false;
		}
		else
		{
			hitTesting = true;

			var scale9Grid:Rectangle = graphics.__owner.__scale9Grid;

			var hasScale9Grid = scale9Grid != null && !graphics.__owner.__isMask && Math.abs(graphics.__owner.__rotation) < 0.02;

			if (hasScale9Grid)
			{
				x = toScale9Position(x, scale9Grid.x, scale9Grid.width, bounds.width, graphics.__owner.scaleX);
				y = toScale9Position(y, scale9Grid.y, scale9Grid.height, bounds.height, graphics.__owner.scaleY);
			}

			x -= bounds.x;
			y -= bounds.y;

			canvas = new NanoVGCanvas();

			fillCommands.clear();
			strokeCommands.clear();

			hasFill = false;
			hasStroke = false;

			fillSource = null;
			strokeSource = null;

			canvas.newPath();
			canvas.evenOdd = true;

			var data = renderOrHitTestReader;
			data.reset();
			data.buffer = graphics.__commands;

			var penX = 0.0;
			var penY = 0.0;
			var hasPen = false;

			for (type in graphics.__commands.types)
			{
				switch (type)
				{
					case CUBIC_CURVE_TO:
						var c = data.readCubicCurveTo();
						penX = c.anchorX;
						penY = c.anchorY;
						hasPen = true;
						fillCommands.cubicCurveTo(c.controlX1, c.controlY1, c.controlX2, c.controlY2, c.anchorX, c.anchorY);
						strokeCommands.cubicCurveTo(c.controlX1, c.controlY1, c.controlX2, c.controlY2, c.anchorX, c.anchorY);

					case CURVE_TO:
						var c = data.readCurveTo();
						penX = c.anchorX;
						penY = c.anchorY;
						hasPen = true;
						fillCommands.curveTo(c.controlX, c.controlY, c.anchorX, c.anchorY);
						strokeCommands.curveTo(c.controlX, c.controlY, c.anchorX, c.anchorY);

					case LINE_TO:
						var c = data.readLineTo();
						penX = c.x;
						penY = c.y;
						hasPen = true;
						fillCommands.lineTo(c.x, c.y);
						strokeCommands.lineTo(c.x, c.y);

					case MOVE_TO:
						var c = data.readMoveTo();
						penX = c.x;
						penY = c.y;
						hasPen = true;
						fillCommands.moveTo(c.x, c.y);
						strokeCommands.moveTo(c.x, c.y);

					case LINE_STYLE:
						endStroke();

						if (hasStroke && canvas.inStroke(x, y))
						{
							data.destroy();
							NanoVGGraphics.graphics = null;
							return true;
						}

						var c = data.readLineStyle();
						strokeCommands.lineStyle(c.thickness, c.color, 1, c.pixelHinting, c.scaleMode, c.caps, c.joints, c.miterLimit);

					case LINE_GRADIENT_STYLE:
						var c = data.readLineGradientStyle();
						strokeCommands.lineGradientStyle(c.type, c.colors, c.alphas, c.ratios, c.matrix, c.spreadMethod, c.interpolationMethod,
							c.focalPointRatio);

					case LINE_BITMAP_STYLE:
						var c = data.readLineBitmapStyle();
						strokeCommands.lineBitmapStyle(c.bitmap, c.matrix, c.repeat, c.smooth);

					case END_FILL:
						data.readEndFill();
						endFill();

						if (hasFill && canvas.inFill(x, y))
						{
							data.destroy();
							NanoVGGraphics.graphics = null;
							return true;
						}

						endStroke();

						if (hasStroke && canvas.inStroke(x, y))
						{
							data.destroy();
							NanoVGGraphics.graphics = null;
							return true;
						}

						hasFill = false;
						bitmapFill = null;
						bitmapFillMatrix = null;

					case BEGIN_BITMAP_FILL, BEGIN_FILL, BEGIN_GRADIENT_FILL, BEGIN_SHADER_FILL:
						endFill();

						if (hasFill && canvas.inFill(x, y))
						{
							data.destroy();
							NanoVGGraphics.graphics = null;
							return true;
						}

						endStroke();

						if (hasStroke && canvas.inStroke(x, y))
						{
							data.destroy();
							NanoVGGraphics.graphics = null;
							return true;
						}

						// A fill starts where the pen is, as in Flash
						if (hasPen)
						{
							fillCommands.moveTo(penX, penY);
						}

						if (type == BEGIN_BITMAP_FILL)
						{
							var c = data.readBeginBitmapFill();
							fillCommands.beginBitmapFill(c.bitmap, c.matrix, c.repeat, c.smooth);
							strokeCommands.beginBitmapFill(c.bitmap, c.matrix, c.repeat, c.smooth);
						}
						else if (type == BEGIN_GRADIENT_FILL)
						{
							var c = data.readBeginGradientFill();
							fillCommands.beginGradientFill(c.type, c.colors, c.alphas, c.ratios, c.matrix, c.spreadMethod, c.interpolationMethod,
								c.focalPointRatio);
							strokeCommands.beginGradientFill(c.type, c.colors, c.alphas, c.ratios, c.matrix, c.spreadMethod, c.interpolationMethod,
								c.focalPointRatio);
						}
						else if (type == BEGIN_SHADER_FILL)
						{
							var c = data.readBeginShaderFill();
							fillCommands.beginShaderFill(c.shaderBuffer);
							strokeCommands.beginShaderFill(c.shaderBuffer);
						}
						else
						{
							var c = data.readBeginFill();
							fillCommands.beginFill(c.color, 1);
							strokeCommands.beginFill(c.color, 1);
						}

					case DRAW_CIRCLE:
						var c = data.readDrawCircle();
						fillCommands.drawCircle(c.x, c.y, c.radius);
						strokeCommands.drawCircle(c.x, c.y, c.radius);

					case DRAW_ELLIPSE:
						var c = data.readDrawEllipse();
						fillCommands.drawEllipse(c.x, c.y, c.width, c.height);
						strokeCommands.drawEllipse(c.x, c.y, c.width, c.height);

					case DRAW_RECT:
						var c = data.readDrawRect();
						fillCommands.drawRect(c.x, c.y, c.width, c.height);
						strokeCommands.drawRect(c.x, c.y, c.width, c.height);

					case DRAW_ROUND_RECT:
						var c = data.readDrawRoundRect();
						fillCommands.drawRoundRect(c.x, c.y, c.width, c.height, c.ellipseWidth, c.ellipseHeight);
						strokeCommands.drawRoundRect(c.x, c.y, c.width, c.height, c.ellipseWidth, c.ellipseHeight);

					case WINDING_EVEN_ODD:
						data.readWindingEvenOdd();
						canvas.evenOdd = true;

					case WINDING_NON_ZERO:
						data.readWindingNonZero();
						canvas.evenOdd = false;

					default:
						data.skip(type);
				}
			}

			var hitTest = false;

			if (fillCommands.length > 0)
			{
				endFill();
			}

			if (hasFill && canvas.inFill(x, y))
			{
				hitTest = true;
			}

			if (strokeCommands.length > 0)
			{
				endStroke();
			}

			if (hasStroke && canvas.inStroke(x, y))
			{
				hitTest = true;
			}

			data.destroy();

			NanoVGGraphics.graphics = null;
			return hitTest;
		}

		return false;
	}

	@:noCompletion private static inline function isCCW(x1:Float, y1:Float, x2:Float, y2:Float, x3:Float, y3:Float):Bool
	{
		return ((x2 - x1) * (y3 - y1) - (y2 - y1) * (x3 - x1)) < 0;
	}

	@:noCompletion private static function normalizeUVT(uvt:Vector<Float>, skipT:Bool = false):NormalizedUVT
	{
		var max:Float = Math.NEGATIVE_INFINITY;
		var tmp = Math.NEGATIVE_INFINITY;
		var len = uvt.length;

		for (t in 1...len + 1)
		{
			if (skipT && t % 3 == 0)
			{
				continue;
			}

			tmp = uvt[t - 1];

			if (max < tmp)
			{
				max = tmp;
			}
		}

		if (!skipT)
		{
			return {max: max, uvt: uvt};
		}

		var result = new Vector<Float>();

		for (t in 1...len + 1)
		{
			if (skipT && t % 3 == 0)
			{
				continue;
			}

			result.push(uvt[t - 1]);
		}

		return {max: max, uvt: result};
	}

	@:noCompletion private static function applyScale9Grid(x:Float, y:Float, scaledX:Float, scaledY:Float):Void
	{
		applyScale9GridUnscaledX(x);
		applyScale9GridUnscaledY(y);
		applyScale9GridScaledX(scaledX);
		applyScale9GridScaledY(scaledY);
	}

	// Apart from playCommands, which was too big for a browser to optimize
	@:noCompletion private static function playDrawQuads(x:Float, y:Float):Bool
	{
		var c = playCommandsReader.readDrawQuads();
		var rects = c.rects;
		var indices = c.indices;
		var transforms = c.transforms;

		var hasIndices = (indices != null);
		var transformABCD = false, transformXY = false;

		var length = hasIndices ? indices.length : Math.floor(rects.length / 4);
		if (length == 0) return false;

		if (transforms != null)
		{
			if (transforms.length >= length * 6)
			{
				transformABCD = true;
				transformXY = true;
			}
			else if (transforms.length >= length * 4)
			{
				transformABCD = true;
			}
			else if (transforms.length >= length * 2)
			{
				transformXY = true;
			}
		}

		var tileRect = Rectangle.__pool.get();
		var tileTransform = Matrix.__pool.get();

		var source = bitmapFill != null ? NanoVGSource.fromBitmap(bitmapFill, false, fillSource.smooth) : NanoVGSource.fromColor(fillSource.color, fillSource.alpha);
		source.matrix = new Matrix();

		var transform = graphics.__renderTransform;
		// var roundPixels = renderer.__roundPixels;

		var ri:Int;
		var ti:Int;

		for (i in 0...length)
		{
			ri = (hasIndices ? (indices[i] * 4) : i * 4);
			if (ri < 0) continue;

			// TODO: scale9Grid
			tileRect.setTo(rects[ri], rects[ri + 1], rects[ri + 2], rects[ri + 3]);

			if (tileRect.width <= 0 || tileRect.height <= 0)
			{
				continue;
			}

			if (transformABCD && transformXY)
			{
				ti = i * 6;
				tileTransform.setTo(transforms[ti], transforms[ti + 1], transforms[ti + 2], transforms[ti + 3], transforms[ti + 4],
					transforms[ti + 5]);
			}
			else if (transformABCD)
			{
				ti = i * 4;
				tileTransform.setTo(transforms[ti], transforms[ti + 1], transforms[ti + 2], transforms[ti + 3], tileRect.x, tileRect.y);
			}
			else if (transformXY)
			{
				ti = i * 2;
				tileTransform.tx = transforms[ti];
				tileTransform.ty = transforms[ti + 1];
			}
			else
			{
				tileTransform.tx = tileRect.x;
				tileTransform.ty = tileRect.y;
			}

			tileTransform.tx += x;
			tileTransform.ty += y;
			tileTransform.concat(transform);

			// if (roundPixels) {

			// 	tileTransform.tx = Math.round (tileTransform.tx);
			// 	tileTransform.ty = Math.round (tileTransform.ty);

			// }

			canvas.setMatrix(tileTransform);
			source.matrix.setTo(1, 0, 0, 1, -tileRect.x, -tileRect.y);
			canvas.newPath();
			canvas.rectangle(0, 0, tileRect.width, tileRect.height);
			canvas.fill(source, NanoVGGraphics.worldAlpha);
		}

		Rectangle.__pool.release(tileRect);
		Matrix.__pool.release(tileTransform);

		canvas.newPath();
		canvas.setMatrix(graphics.__renderTransform);

		return true;
	}

	@:noCompletion private static function playDrawTriangles(scale9Grid:Rectangle):Bool
	{
		var c = playCommandsReader.readDrawTriangles();
		var hasScale9Grid = scale9Grid != null;
		var offsetX = bounds.x;
		var offsetY = bounds.y;
		var v = c.vertices;
		var ind = c.indices;
		var uvt = c.uvtData;
		var colorFill = bitmapFill == null;

		if (colorFill && uvt != null)
		{
			return false;
		}

		var width = 0;
		var height = 0;
		var source = NanoVGSource.fromBitmap(bitmapFill, true, fillSource != null && fillSource.smooth);
		source.matrix = new Matrix();

		if (!colorFill && uvt != null)
		{
			var skipT = c.uvtData.length != v.length;
			var normalizedUVT = normalizeUVT(uvt, skipT);
			var maxUVT = normalizedUVT.max;
			uvt = normalizedUVT.uvt;

			if (maxUVT > 1)
			{
				width = Std.int(bounds.width);
				height = Std.int(bounds.height);
			}
			else
			{
				width = bitmapFill.width;
				height = bitmapFill.height;
			}
		}

		var i = 0;
		var l = ind.length;

		var a_:Int, b_:Int, c_:Int;
		var iax:Int, iay:Int, ibx:Int, iby:Int, icx:Int, icy:Int;
		var x1:Float, y1:Float, x2:Float, y2:Float, x3:Float, y3:Float;
		var uvx1:Float, uvy1:Float, uvx2:Float, uvy2:Float, uvx3:Float, uvy3:Float;
		var denom:Float;
		var t1:Float, t2:Float, t3:Float, t4:Float;
		var dx:Float, dy:Float;

		canvas.antiAlias = false;

		while (i < l)
		{
			a_ = i;
			b_ = i + 1;
			c_ = i + 2;

			iax = ind[a_] * 2;
			iay = ind[a_] * 2 + 1;
			ibx = ind[b_] * 2;
			iby = ind[b_] * 2 + 1;
			icx = ind[c_] * 2;
			icy = ind[c_] * 2 + 1;

			if (hasScale9Grid)
			{
				var scaledX1 = toScale9Position(v[iax], scale9Grid.x, scale9Grid.width, bounds.width, graphics.__owner.scaleX);
				var scaledY1 = toScale9Position(v[iay], scale9Grid.y, scale9Grid.height, bounds.height, graphics.__owner.scaleY);
				var scaledX2 = toScale9Position(v[ibx], scale9Grid.x, scale9Grid.width, bounds.width, graphics.__owner.scaleX);
				var scaledY2 = toScale9Position(v[iby], scale9Grid.y, scale9Grid.height, bounds.height, graphics.__owner.scaleY);
				var scaledX3 = toScale9Position(v[icx], scale9Grid.x, scale9Grid.width, bounds.width, graphics.__owner.scaleX);
				var scaledY3 = toScale9Position(v[icy], scale9Grid.y, scale9Grid.height, bounds.height, graphics.__owner.scaleY);

				applyScale9Grid(v[iax], v[iay], scaledX1, scaledY1);
				applyScale9Grid(v[ibx], v[iby], scaledX2, scaledY2);
				applyScale9Grid(v[icx], v[icy], scaledX3, scaledY3);

				x1 = scaledX1 - offsetX;
				y1 = scaledY1 - offsetY;
				x2 = scaledX2 - offsetX;
				y2 = scaledY2 - offsetY;
				x3 = scaledX3 - offsetX;
				y3 = scaledY3 - offsetY;
			}
			else
			{
				x1 = v[iax] - offsetX;
				y1 = v[iay] - offsetY;
				x2 = v[ibx] - offsetX;
				y2 = v[iby] - offsetY;
				x3 = v[icx] - offsetX;
				y3 = v[icy] - offsetY;
			}

			switch (c.culling)
			{
				case POSITIVE:
					if (!isCCW(x1, y1, x2, y2, x3, y3))
					{
						i += 3;
						continue;
					}

				case NEGATIVE:
					if (isCCW(x1, y1, x2, y2, x3, y3))
					{
						i += 3;
						continue;
					}

				default:
			}

			canvas.newPath();
			canvas.moveTo(x1, y1);
			canvas.lineTo(x2, y2);
			canvas.lineTo(x3, y3);
			canvas.closePath();

			if (colorFill || uvt == null)
			{
				fillPath(hasScale9Grid);

				i += 3;
				continue;
			}

			uvx1 = uvt[iax] * width;
			uvx2 = uvt[ibx] * width;
			uvx3 = uvt[icx] * width;
			uvy1 = uvt[iay] * height;
			uvy2 = uvt[iby] * height;
			uvy3 = uvt[icy] * height;

			denom = uvx1 * (uvy3 - uvy2) - uvx2 * uvy3 + uvx3 * uvy2 + (uvx2 - uvx3) * uvy1;

			if (denom == 0)
			{
				i += 3;
				continue;
			}

			t1 = -(uvy1 * (x3 - x2) - uvy2 * x3 + uvy3 * x2 + (uvy2 - uvy3) * x1) / denom;
			t2 = (uvy2 * y3 + uvy1 * (y2 - y3) - uvy3 * y2 + (uvy3 - uvy2) * y1) / denom;
			t3 = (uvx1 * (x3 - x2) - uvx2 * x3 + uvx3 * x2 + (uvx2 - uvx3) * x1) / denom;
			t4 = -(uvx2 * y3 + uvx1 * (y2 - y3) - uvx3 * y2 + (uvx3 - uvx2) * y1) / denom;
			dx = (uvx1 * (uvy3 * x2 - uvy2 * x3) + uvy1 * (uvx2 * x3 - uvx3 * x2) + (uvx3 * uvy2 - uvx2 * uvy3) * x1) / denom;
			dy = (uvx1 * (uvy3 * y2 - uvy2 * y3) + uvy1 * (uvx2 * y3 - uvx3 * y2) + (uvx3 * uvy2 - uvx2 * uvy3) * y1) / denom;

			source.matrix.setTo(t1, t2, t3, t4, dx, dy);
			canvas.fill(source);

			i += 3;
		}

		canvas.antiAlias = true;

		return true;
	}

	@:noCompletion private static function playCommands(commands:DrawCommandBuffer, stroke:Bool = false):Void
	{
		if (commands.length == 0) return;

		bounds = graphics.__bounds;

		var offsetX = bounds.x;
		var offsetY = bounds.y;

		var positionX = 0.0;
		var positionY = 0.0;

		var closeGap = false;
		var startX = 0.0;
		var startY = 0.0;
		var setStart = false;

		canvas.evenOdd = true;
		canvas.antiAlias = true;

		var hasPath:Bool = false;

		var scale9Grid:Rectangle = graphics.__owner.__scale9Grid;

		var hasScale9Grid = scale9Grid != null && !graphics.__owner.__isMask && graphics.__worldTransform.b == 0 && graphics.__worldTransform.c == 0;

		if (!hasScale9Grid)
		{
			scale9Grid = null;
			if (fillScale9Bounds != null)
			{
				fillScale9Bounds.clear();
			}
			if (strokeScale9Bounds != null)
			{
				strokeScale9Bounds.clear();
			}
		}

		var data = playCommandsReader;
		data.reset();
		data.buffer = commands;

		var x:Float;
		var y:Float;
		var width:Float;
		var height:Float;

		for (type in commands.types)
		{
			switch (type)
			{
				case CUBIC_CURVE_TO:
					var c = data.readCubicCurveTo();
					if (!hasPath && !setStart)
					{
						canvas.moveTo(-offsetX, -offsetY);
					}
					hasPath = true;

					if (hasScale9Grid)
					{
						var scaledControlX1 = toScale9Position(c.controlX1, scale9Grid.x, scale9Grid.width, bounds.width, graphics.__owner.scaleX);
						var scaledControlY1 = toScale9Position(c.controlY1, scale9Grid.y, scale9Grid.height, bounds.height, graphics.__owner.scaleY);
						var scaledControlX2 = toScale9Position(c.controlX2, scale9Grid.x, scale9Grid.width, bounds.width, graphics.__owner.scaleX);
						var scaledControlY2 = toScale9Position(c.controlY2, scale9Grid.y, scale9Grid.height, bounds.height, graphics.__owner.scaleY);
						var scaledAnchorX = toScale9Position(c.anchorX, scale9Grid.x, scale9Grid.width, bounds.width, graphics.__owner.scaleX);
						var scaledAnchorY = toScale9Position(c.anchorY, scale9Grid.y, scale9Grid.height, bounds.height, graphics.__owner.scaleY);

						applyScale9Grid(c.anchorX, c.anchorY, scaledAnchorX, scaledAnchorY);

						canvas.curveTo(scaledControlX1
							- offsetX, scaledControlY1
							- offsetY, scaledControlX2
							- offsetX, scaledControlY2
							- offsetY,
							scaledAnchorX
							- offsetX, scaledAnchorY
							- offsetY);

						positionX = scaledAnchorX;
						positionY = scaledAnchorY;
					}
					else
					{
						canvas.curveTo(c.controlX1
							- offsetX, c.controlY1
							- offsetY, c.controlX2
							- offsetX, c.controlY2
							- offsetY, c.anchorX
							- offsetX,
							c.anchorY
							- offsetY);

						positionX = c.anchorX;
						positionY = c.anchorY;
					}

				case CURVE_TO:
					var c = data.readCurveTo();
					if (!hasPath && !setStart)
					{
						canvas.moveTo(-offsetX, -offsetY);
					}
					hasPath = true;

					if (hasScale9Grid)
					{
						var scaledControlX = toScale9Position(c.controlX, scale9Grid.x, scale9Grid.width, bounds.width, graphics.__owner.scaleX);
						var scaledControlY = toScale9Position(c.controlY, scale9Grid.y, scale9Grid.height, bounds.height, graphics.__owner.scaleY);
						var scaledAnchorX = toScale9Position(c.anchorX, scale9Grid.x, scale9Grid.width, bounds.width, graphics.__owner.scaleX);
						var scaledAnchorY = toScale9Position(c.anchorY, scale9Grid.y, scale9Grid.height, bounds.height, graphics.__owner.scaleY);

						applyScale9Grid(c.anchorX, c.anchorY, scaledAnchorX, scaledAnchorY);

						canvas.quadraticCurveTo(scaledControlX - offsetX, scaledControlY - offsetY, scaledAnchorX - offsetX, scaledAnchorY - offsetY);

						positionX = scaledAnchorX;
						positionY = scaledAnchorY;
					}
					else
					{
						canvas.quadraticCurveTo(c.controlX - offsetX, c.controlY - offsetY, c.anchorX - offsetX, c.anchorY - offsetY);

						positionX = c.anchorX;
						positionY = c.anchorY;
					}

				case DRAW_CIRCLE:
					var c = data.readDrawCircle();
					hasPath = true;

					if (hasScale9Grid)
					{
						var scaledLeft = toScale9Position(c.x - c.radius, scale9Grid.x, scale9Grid.width, bounds.width, graphics.__owner.scaleX);
						var scaledTop = toScale9Position(c.y - c.radius, scale9Grid.y, scale9Grid.height, bounds.height, graphics.__owner.scaleY);
						var scaledRight = toScale9Position(c.x + c.radius, scale9Grid.x, scale9Grid.width, bounds.width, graphics.__owner.scaleX);
						var scaledBottom = toScale9Position(c.y + c.radius, scale9Grid.y, scale9Grid.height, bounds.height, graphics.__owner.scaleY);

						applyScale9Grid(c.x - c.radius, c.y - c.radius, scaledLeft, scaledTop);
						applyScale9Grid(c.x + c.radius, c.y + c.radius, scaledRight, scaledBottom);

						x = scaledLeft - offsetX;
						y = scaledTop - offsetY;
						width = scaledRight - scaledLeft;
						height = scaledBottom - scaledTop;

						if (width != 0.0 || height != 0.0)
						{
							canvas.ellipse(x, y, width, height);
						}
					}
					else if (c.radius != 0.0)
					{
						// flash doesn't draw the circle if the radius is zero
						canvas.ellipse(c.x - offsetX - c.radius, c.y - offsetY - c.radius, c.radius * 2, c.radius * 2);
					}

				case DRAW_ELLIPSE:
					var c = data.readDrawEllipse();
					hasPath = true;

					if (hasScale9Grid)
					{
						// TODO: this is not how Flash behaves!
						// Flash seems to use multiple curves instead
						var scaledLeft = toScale9Position(c.x, scale9Grid.x, scale9Grid.width, bounds.width, graphics.__owner.scaleX);
						var scaledTop = toScale9Position(c.y, scale9Grid.y, scale9Grid.height, bounds.height, graphics.__owner.scaleY);
						var scaledRight = toScale9Position(c.x + c.width, scale9Grid.x, scale9Grid.width, bounds.width, graphics.__owner.scaleX);
						var scaledBottom = toScale9Position(c.y + c.height, scale9Grid.y, scale9Grid.height, bounds.height, graphics.__owner.scaleY);

						applyScale9Grid(c.x, c.y, scaledLeft, scaledTop);
						applyScale9Grid(c.x + c.width, c.y + c.height, scaledRight, scaledBottom);

						x = scaledLeft;
						y = scaledTop;
						width = scaledRight - scaledLeft;
						height = scaledBottom - scaledTop;
					}
					else
					{
						x = c.x;
						y = c.y;
						width = c.width;
						height = c.height;
					}

					if (width != 0.0 || height != 0.0)
					{
						// flash doesn't draw the ellipse if both the width and
						// height are zero
						x -= offsetX;
						y -= offsetY;

							canvas.ellipse(x, y, width, height);
					}

				case DRAW_ROUND_RECT:
					var c = data.readDrawRoundRect();
					hasPath = true;
					drawRoundRect(c.x - offsetX, c.y - offsetY, c.width, c.height, c.ellipseWidth, c.ellipseHeight, scale9Grid, bounds.width, bounds.height,
						graphics.__owner.scaleX, graphics.__owner.scaleY);

				case LINE_TO:
					var c = data.readLineTo();
					if (!hasPath && !setStart)
					{
						canvas.moveTo(-offsetX, -offsetY);
					}
					hasPath = true;

					if (hasScale9Grid)
					{
						var scaledX = toScale9Position(c.x, scale9Grid.x, scale9Grid.width, bounds.width, graphics.__owner.scaleX);
						var scaledY = toScale9Position(c.y, scale9Grid.y, scale9Grid.height, bounds.height, graphics.__owner.scaleY);

						applyScale9Grid(c.x, c.y, scaledX, scaledY);

						if (positionX != scaledX || positionY != scaledY)
						{
							canvas.lineTo(scaledX - offsetX, scaledY - offsetY);
						}

						positionX = scaledX;
						positionY = scaledY;
					}
					else
					{
						if (positionX != c.x || positionY != c.y)
						{
							// flash doesn't draw the line if the previous
							// position is equal to the new position
							canvas.lineTo(c.x - offsetX, c.y - offsetY);
						}

						positionX = c.x;
						positionY = c.y;
					}

					if (positionX == startX && positionY == startY)
					{
						closeGap = true;
					}

				case MOVE_TO:
					var c = data.readMoveTo();

					if (hasScale9Grid)
					{
						var scaledX = toScale9Position(c.x, scale9Grid.x, scale9Grid.width, bounds.width, graphics.__owner.scaleX);
						var scaledY = toScale9Position(c.y, scale9Grid.y, scale9Grid.height, bounds.height, graphics.__owner.scaleY);

						applyScale9Grid(c.x, c.y, scaledX, scaledY);

						canvas.moveTo(scaledX - offsetX, scaledY - offsetY);

						positionX = scaledX;
						positionY = scaledY;
					}
					else
					{
						canvas.moveTo(c.x - offsetX, c.y - offsetY);

						positionX = c.x;
						positionY = c.y;
					}

					if (setStart && positionX != startX && positionY != startY)
					{
						closeGap = true;
					}

					startX = positionX;
					startY = positionY;
					setStart = true;

				case LINE_STYLE:
					var c = data.readLineStyle();
					if (stroke && hasStroke)
					{
						closePath(true);
					}

					canvas.moveTo(positionX - offsetX, positionY - offsetY);

					if (c.thickness == null)
					{
						hasStroke = false;
					}
					else
					{
						hasStroke = true;

						canvas.lineWidth = (c.thickness > 0 ? c.thickness : 1);

						if (c.joints == null)
						{
							canvas.lineJoin = ROUND;
						}
						else
						{
							canvas.lineJoin = switch (c.joints)
							{
								case MITER: MITER;
								case BEVEL: BEVEL;
								default: ROUND;
							}
						}

						if (c.caps == null)
						{
							canvas.lineCap = ROUND;
						}
						else
						{
							canvas.lineCap = switch (c.caps)
							{
								case NONE: BUTT;
								case SQUARE: SQUARE;
								default: ROUND;
							}
						}

						canvas.miterLimit = c.miterLimit;

						strokeSource = NanoVGSource.fromColor(c.color, c.alpha);
					}

					bitmapStroke = null;
					bitmapStrokeMatrix = null;

				case LINE_GRADIENT_STYLE:
					var c = data.readLineGradientStyle();
					if (stroke && hasStroke)
					{
						closePath(true);
					}

					canvas.moveTo(positionX - offsetX, positionY - offsetY);
					strokeSource = createGradientSource(c.type, c.colors, c.alphas, c.ratios, c.matrix, c.focalPointRatio);

					hasStroke = true;

					bitmapStroke = null;
					bitmapStrokeMatrix = null;

				case LINE_BITMAP_STYLE:
					var c = data.readLineBitmapStyle();
					if (stroke && hasStroke)
					{
						closePath(true);
					}

					canvas.moveTo(positionX - offsetX, positionY - offsetY);

					strokeSource = NanoVGSource.fromBitmap(c.bitmap, c.repeat, c.smooth && allowSmoothing);
					bitmapStroke = c.bitmap;
					bitmapStrokeMatrix = c.matrix;

					if (strokeScale9Bounds != null)
					{
						strokeScale9Bounds.clear();
					}
					else if (hasScale9Grid && bitmapStroke != null)
					{
						strokeScale9Bounds = new Scale9GridBounds();
					}

					hasStroke = true;

				case BEGIN_BITMAP_FILL:
					var c = data.readBeginBitmapFill();

					fillSource = NanoVGSource.fromBitmap(c.bitmap, c.repeat, c.smooth && allowSmoothing);
					bitmapFill = c.bitmap;
					bitmapFillMatrix = c.matrix;

					bitmapRepeat = c.repeat;

					hasFill = true;

					if (fillScale9Bounds != null)
					{
						fillScale9Bounds.clear();
					}
					else if (hasScale9Grid && bitmapFill != null)
					{
						fillScale9Bounds = new Scale9GridBounds();
					}

				case BEGIN_FILL:
					var c = data.readBeginFill();
					if (c.alpha < 0.005)
					{
						hasFill = false;
					}
					else
					{
						fillSource = NanoVGSource.fromColor(c.color, c.alpha);
						hasFill = true;
					}

					bitmapFill = null;
					bitmapFillMatrix = null;

					if (fillScale9Bounds != null)
					{
						fillScale9Bounds.clear();
					}

				case BEGIN_GRADIENT_FILL:
					var c = data.readBeginGradientFill();

					fillSource = createGradientSource(c.type, c.colors, c.alphas, c.ratios, c.matrix, c.focalPointRatio);

					hasFill = true;
					bitmapFill = null;
					bitmapFillMatrix = null;

					if (fillScale9Bounds != null)
					{
						fillScale9Bounds.clear();
					}

				case BEGIN_SHADER_FILL:
					var c = data.readBeginShaderFill();
					var shaderBuffer = c.shaderBuffer;

					if (shaderBuffer.inputCount > 0)
					{
						bitmapFill = shaderBuffer.inputs[0];
						fillSource = NanoVGSource.fromBitmap(bitmapFill, shaderBuffer.inputWrap[0] != CLAMP, shaderBuffer.inputFilter[0] != NEAREST && allowSmoothing);
						hasFill = true;

						bitmapFillMatrix = null;
						bitmapRepeat = false;
					}

					if (fillScale9Bounds != null)
					{
						fillScale9Bounds.clear();
					}

				case DRAW_QUADS:
					if (!playDrawQuads(positionX - offsetX, positionY - offsetY)) return;

				case DRAW_TRIANGLES:
					if (!playDrawTriangles(scale9Grid)) break;

				case DRAW_RECT:
					var c = data.readDrawRect();
					hasPath = true;

					if (hasScale9Grid)
					{
						var scaledLeft = toScale9Position(c.x, scale9Grid.x, scale9Grid.width, bounds.width, graphics.__owner.scaleX);
						var scaledTop = toScale9Position(c.y, scale9Grid.y, scale9Grid.height, bounds.height, graphics.__owner.scaleY);
						var scaledRight = toScale9Position(c.x + c.width, scale9Grid.x, scale9Grid.width, bounds.width, graphics.__owner.scaleX);
						var scaledBottom = toScale9Position(c.y + c.height, scale9Grid.y, scale9Grid.height, bounds.height, graphics.__owner.scaleY);

						applyScale9Grid(c.x, c.y, scaledLeft, scaledTop);
						applyScale9Grid(c.x + c.width, c.y + c.height, scaledRight, scaledBottom);

						var scaledWidth = scaledRight - scaledLeft;
						var scaledHeight = scaledBottom - scaledTop;
						if (scaledWidth != 0.0 || scaledHeight != 0.0)
						{
							canvas.rectangle(scaledLeft - offsetX, scaledTop - offsetY, scaledWidth, scaledHeight);
						}
					}
					else if (c.width != 0.0 || c.height != 0.0)
					{
						// flash doesn't draw the rectangle if both the width
						// and height are zero
						canvas.rectangle(c.x - offsetX, c.y - offsetY, c.width, c.height);
					}

				case WINDING_EVEN_ODD:
					data.readWindingEvenOdd();
					canvas.evenOdd = true;

				case WINDING_NON_ZERO:
					data.readWindingNonZero();
					canvas.evenOdd = false;

				default:
					data.skip(type);
			}
		}

		data.destroy();

		if (hasPath)
		{
			if (stroke && hasStroke)
			{
				if (hasFill)
				{
					if (positionX != startX || positionY != startY)
					{
						canvas.lineTo(startX - offsetX, startY - offsetY);
						closeGap = true;
					}

					if (closeGap) closePath(true);
				}
				else if (closeGap && positionX == startX && positionY == startY)
				{
					closePath(true);
				}

				strokePath();
			}

			if (!stroke && hasFill)
			{
				fillPath(hasScale9Grid);
				canvas.closePath();
			}
		}
	}

	@:noCompletion private static function fillPath(hasScale9Grid:Bool):Void
	{
		if (hitTesting) return;

		canvas.save();
		canvas.translate(-bounds.x, -bounds.y);

		if (hasScale9Grid && fillScale9Bounds != null && bitmapFill != null)
		{
			var scaleX = fillScale9Bounds.getScaleX();
			var scaleY = fillScale9Bounds.getScaleY();

			if (scaleX > 0.0 && scaleY > 0.0)
			{
				canvas.scale(scaleX, scaleY);

				var remX = fillScale9Bounds.unscaledMinX % bitmapFill.width;
				var remY = fillScale9Bounds.unscaledMinY % bitmapFill.height;

				var adjustedRemX = (fillScale9Bounds.scale9MinX % (bitmapFill.width * scaleX)) / scaleX;
				var adjustedRemY = (fillScale9Bounds.scale9MinY % (bitmapFill.height * scaleY)) / scaleY;

				canvas.translate(adjustedRemX - remX, adjustedRemY - remY);
			}
		}

		if (bitmapFill != null) fillSource.matrix = bitmapFillMatrix;

		canvas.fill(fillSource);
		canvas.restore();
	}

	public static function render(graphics:Graphics, renderer:Context3DRenderer, worldTransform:Matrix, allowRenderSizeReuse:Bool = false):Void
	{
		NanoVGGraphics.graphics = graphics;
		NanoVGGraphics.allowSmoothing = renderer.__allowSmoothing;
		NanoVGGraphics.worldAlpha = renderer.__getAlpha(graphics.__owner.__worldAlpha);

		#if (openfl_disable_hdpi || openfl_disable_hdpi_graphics)
		var pixelRatio = 1;
		#else
		var pixelRatio = renderer.__pixelRatio;
		#end

		var scale9Grid:Rectangle = graphics.__owner.__scale9Grid;

		var hasScale9Grid = scale9Grid != null && !graphics.__owner.__isMask && graphics.__worldTransform.b == 0 && graphics.__worldTransform.c == 0;

		if (hasScale9Grid)
		{
			graphics.__bitmapScaleX = graphics.__owner.scaleX;
			graphics.__bitmapScaleY = graphics.__owner.scaleY;
		}
		else
		{
			graphics.__bitmapScaleX = 1;
			graphics.__bitmapScaleY = 1;
		}

		graphics.__update(worldTransform, pixelRatio, allowRenderSizeReuse);

		var width = graphics.__renderWidth;
		var height = graphics.__renderHeight;

		if (graphics.__bitmap == null || graphics.__bitmap.width != width || graphics.__bitmap.height != height)
		{
			graphics.__softwareDirty = true;
		}

		if (!graphics.__softwareDirty || graphics.__managed)
		{
			NanoVGGraphics.graphics = null;
			return;
		}

		bounds = graphics.__bounds;

		if (!graphics.__visible || graphics.__commands.length == 0 || bounds == null || width < 1 || height < 1)
		{
			graphics.__disposeBitmap();
		}
		else
		{
			hitTesting = false;

			var context = renderer.__context3D;
			prepareGradients(context);

			if (graphics.__bitmap == null || graphics.__bitmap.width != width || graphics.__bitmap.height != height)
			{
				graphics.__disposeBitmap();
				graphics.__bitmap = BitmapData.fromTexture(context.createRectangleTexture(width, height, BGRA, true), false);
			}

			canvas = new NanoVGCanvas();
			if (!canvas.begin(context, graphics.__bitmap.__texture, true))
			{
				NanoVGGraphics.graphics = null;
				return;
			}
			canvas.setMatrix(graphics.__renderTransform);

			fillCommands.clear();
			strokeCommands.clear();

			hasFill = false;
			hasStroke = false;

			fillSource = null;
			strokeSource = null;

			var hasLineStyle = false;
			var initStrokeX = 0.0;
			var initStrokeY = 0.0;

			var data = renderOrHitTestReader;
			data.reset();
			data.buffer = graphics.__commands;

			var penX = 0.0;
			var penY = 0.0;
			var hasPen = false;

			for (type in graphics.__commands.types)
			{
				switch (type)
				{
					case CUBIC_CURVE_TO:
						var c = data.readCubicCurveTo();
						penX = c.anchorX;
						penY = c.anchorY;
						hasPen = true;
						fillCommands.cubicCurveTo(c.controlX1, c.controlY1, c.controlX2, c.controlY2, c.anchorX, c.anchorY);

						if (hasLineStyle)
						{
							strokeCommands.cubicCurveTo(c.controlX1, c.controlY1, c.controlX2, c.controlY2, c.anchorX, c.anchorY);
						}
						else
						{
							initStrokeX = c.anchorX;
							initStrokeY = c.anchorY;
						}

					case CURVE_TO:
						var c = data.readCurveTo();
						penX = c.anchorX;
						penY = c.anchorY;
						hasPen = true;
						fillCommands.curveTo(c.controlX, c.controlY, c.anchorX, c.anchorY);

						if (hasLineStyle)
						{
							strokeCommands.curveTo(c.controlX, c.controlY, c.anchorX, c.anchorY);
						}
						else
						{
							initStrokeX = c.anchorX;
							initStrokeY = c.anchorY;
						}

					case LINE_TO:
						var c = data.readLineTo();
						penX = c.x;
						penY = c.y;
						hasPen = true;
						fillCommands.lineTo(c.x, c.y);

						if (hasLineStyle)
						{
							strokeCommands.lineTo(c.x, c.y);
						}
						else
						{
							initStrokeX = c.x;
							initStrokeY = c.y;
						}

					case MOVE_TO:
						var c = data.readMoveTo();
						penX = c.x;
						penY = c.y;
						hasPen = true;
						fillCommands.moveTo(c.x, c.y);

						if (hasLineStyle)
						{
							strokeCommands.moveTo(c.x, c.y);
						}
						else
						{
							initStrokeX = c.x;
							initStrokeY = c.y;
						}

					case END_FILL:
						data.readEndFill();
						endFill();
						endStroke();
						hasFill = false;
						bitmapFill = null;
						bitmapFillMatrix = null;
						initStrokeX = 0;
						initStrokeY = 0;

					case LINE_GRADIENT_STYLE:
						var c = data.readLineGradientStyle();

						if (!hasLineStyle && (initStrokeX != 0 || initStrokeY != 0))
						{
							strokeCommands.moveTo(initStrokeX, initStrokeY);
							initStrokeX = 0;
							initStrokeY = 0;
						}

						hasLineStyle = true;
						strokeCommands.lineGradientStyle(c.type, c.colors, c.alphas, c.ratios, c.matrix, c.spreadMethod, c.interpolationMethod,
							c.focalPointRatio);

					case LINE_BITMAP_STYLE:
						var c = data.readLineBitmapStyle();

						if (!hasLineStyle && (initStrokeX != 0 || initStrokeY != 0))
						{
							strokeCommands.moveTo(initStrokeX, initStrokeY);
							initStrokeX = 0;
							initStrokeY = 0;
						}

						hasLineStyle = true;
						strokeCommands.lineBitmapStyle(c.bitmap, c.matrix, c.repeat, c.smooth);

					case LINE_STYLE:
						var c = data.readLineStyle();

						if (!hasLineStyle && c.thickness != null)
						{
							if (initStrokeX != 0 || initStrokeY != 0)
							{
								strokeCommands.moveTo(initStrokeX, initStrokeY);
								initStrokeX = 0;
								initStrokeY = 0;
							}
						}

						hasLineStyle = c.thickness != null;
						strokeCommands.lineStyle(c.thickness, c.color, c.alpha, c.pixelHinting, c.scaleMode, c.caps, c.joints, c.miterLimit);

					case BEGIN_BITMAP_FILL, BEGIN_FILL, BEGIN_GRADIENT_FILL, BEGIN_SHADER_FILL:
						endFill();
						endStroke();

						// A fill starts where the pen is, as in Flash
						if (hasPen)
						{
							fillCommands.moveTo(penX, penY);
						}

						if (type == BEGIN_BITMAP_FILL)
						{
							var c = data.readBeginBitmapFill();
							fillCommands.beginBitmapFill(c.bitmap, c.matrix, c.repeat, c.smooth);
							strokeCommands.beginBitmapFill(c.bitmap, c.matrix, c.repeat, c.smooth);
						}
						else if (type == BEGIN_GRADIENT_FILL)
						{
							var c = data.readBeginGradientFill();
							fillCommands.beginGradientFill(c.type, c.colors, c.alphas, c.ratios, c.matrix, c.spreadMethod, c.interpolationMethod,
								c.focalPointRatio);
							strokeCommands.beginGradientFill(c.type, c.colors, c.alphas, c.ratios, c.matrix, c.spreadMethod, c.interpolationMethod,
								c.focalPointRatio);
						}
						else if (type == BEGIN_SHADER_FILL)
						{
							var c = data.readBeginShaderFill();
							fillCommands.beginShaderFill(c.shaderBuffer);
							strokeCommands.beginShaderFill(c.shaderBuffer);
						}
						else
						{
							var c = data.readBeginFill();
							fillCommands.beginFill(c.color, c.alpha);
							strokeCommands.beginFill(c.color, c.alpha);
						}

					case DRAW_CIRCLE:
						var c = data.readDrawCircle();
						fillCommands.drawCircle(c.x, c.y, c.radius);

						if (hasLineStyle)
						{
							strokeCommands.drawCircle(c.x, c.y, c.radius);
						}

					case DRAW_ELLIPSE:
						var c = data.readDrawEllipse();
						fillCommands.drawEllipse(c.x, c.y, c.width, c.height);

						if (hasLineStyle)
						{
							strokeCommands.drawEllipse(c.x, c.y, c.width, c.height);
						}

					case DRAW_RECT:
						var c = data.readDrawRect();
						fillCommands.drawRect(c.x, c.y, c.width, c.height);

						if (hasLineStyle)
						{
							strokeCommands.drawRect(c.x, c.y, c.width, c.height);
						}

					case DRAW_ROUND_RECT:
						var c = data.readDrawRoundRect();
						fillCommands.drawRoundRect(c.x, c.y, c.width, c.height, c.ellipseWidth, c.ellipseHeight);

						if (hasLineStyle)
						{
							strokeCommands.drawRoundRect(c.x, c.y, c.width, c.height, c.ellipseWidth, c.ellipseHeight);
						}

					case DRAW_QUADS:
						var c = data.readDrawQuads();
						fillCommands.drawQuads(c.rects, c.indices, c.transforms);

					case DRAW_TRIANGLES:
						var c = data.readDrawTriangles();
						fillCommands.drawTriangles(c.vertices, c.indices, c.uvtData, c.culling);

					case WINDING_EVEN_ODD:
						data.readWindingEvenOdd();
						fillCommands.windingEvenOdd();

					case WINDING_NON_ZERO:
						data.readWindingNonZero();
						fillCommands.windingNonZero();

					default:
						data.skip(type);
				}
			}

			if (fillCommands.length > 0)
			{
				endFill();
			}

			if (strokeCommands.length > 0)
			{
				endStroke();
			}

			data.destroy();

			canvas.end();
		}

		graphics.__softwareDirty = false;
		graphics.__dirty = false;
		NanoVGGraphics.graphics = null;
	}
}

private typedef NormalizedUVT =
{
	max:Float,
	uvt:Vector<Float>
}

private class Scale9GridBounds
{
	public var scale9MinX(default, null):Null<Float> = null;
	public var scale9MinY(default, null):Null<Float> = null;

	@:noCompletion private var scale9MaxX:Null<Float> = null;
	@:noCompletion private var scale9MaxY:Null<Float> = null;

	public var unscaledMinX(default, null):Null<Float> = null;
	public var unscaledMinY(default, null):Null<Float> = null;

	@:noCompletion private var unscaledMaxX:Null<Float> = null;
	@:noCompletion private var unscaledMaxY:Null<Float> = null;

	public function new() {}

	public function getScaleX():Float
	{
		if (scale9MaxX == null || unscaledMaxX == null)
		{
			return 1.0;
		}
		var unscaledWidth = unscaledMaxX - unscaledMinX;
		if (unscaledWidth == 0.0)
		{
			return 1.0;
		}
		return (scale9MaxX - scale9MinX) / unscaledWidth;
	}

	public function getScaleY():Float
	{
		if (scale9MaxY == null || unscaledMaxY == null)
		{
			return 1.0;
		}
		var unscaledHeight = unscaledMaxY - unscaledMinY;
		if (unscaledHeight == 0.0)
		{
			return 1.0;
		}
		return (scale9MaxY - scale9MinY) / unscaledHeight;
	}

	public function clear():Void
	{
		unscaledMinX = null;
		unscaledMaxX = null;
		unscaledMinY = null;
		unscaledMaxY = null;
		scale9MinX = null;
		scale9MaxX = null;
		scale9MinY = null;
		scale9MaxY = null;
	}

	public function applyUnscaledX(value:Float):Void
	{
		if (unscaledMinX == null || unscaledMinX > value)
		{
			unscaledMinX = value;
		}
		if (unscaledMaxX == null || unscaledMaxX < value)
		{
			unscaledMaxX = value;
		}
	}

	public function applyUnscaledY(value:Float):Void
	{
		if (unscaledMinY == null || unscaledMinY > value)
		{
			unscaledMinY = value;
		}
		if (unscaledMaxY == null || unscaledMaxY < value)
		{
			unscaledMaxY = value;
		}
	}

	public function applyScaledX(value:Float):Void
	{
		if (scale9MinX == null || scale9MinX > value)
		{
			scale9MinX = value;
		}
		if (scale9MaxX == null || scale9MaxX < value)
		{
			scale9MaxX = value;
		}
	}

	public function applyScaledY(value:Float):Void
	{
		if (scale9MinY == null || scale9MinY > value)
		{
			scale9MinY = value;
		}
		if (scale9MaxY == null || scale9MaxY < value)
		{
			scale9MaxY = value;
		}
	}
}
