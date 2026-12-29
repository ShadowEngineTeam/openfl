package openfl.display._internal;

import lime.graphics.nanovg.NVG;
import lime.graphics.nanovg.NVGColor;
import lime.graphics.nanovg.NVGCompositeOperation;
import lime.graphics.nanovg.NVGContext;
import lime.graphics.nanovg.NVGFontHinting;
import lime.graphics.nanovg.NVGLineCap;
import lime.graphics.nanovg.NVGPaint;
import lime.graphics.nanovg.NVGWinding;
import lime.utils.Float32Array;
import openfl.display.BitmapData;
import openfl.display3D.Context3D;
import openfl.display3D.Context3DClearMask;
import openfl.display3D.backends.bgfx.BGFXContext3D;
import openfl.display3D.Program3D;
import openfl.display3D.textures.TextureBase;
import openfl.geom.Matrix;
import openfl.text.Font;

/**
	What a path is filled or stroked with. The matrix goes from the image or the gradient to the shape.
**/
@SuppressWarnings("checkstyle:FieldDocComment")
class NanoVGSource
{
	public var alpha:Float = 1;
	public var bitmap:BitmapData;
	public var color:Int = 0;
	public var gradient:NanoVGGradient;
	public var matrix:Matrix;
	public var repeat:Bool = false;
	public var smooth:Bool = true;

	public function new() {}

	public static function fromColor(color:Int, alpha:Float = 1):NanoVGSource
	{
		var source = new NanoVGSource();
		source.color = color;
		source.alpha = alpha;
		return source;
	}

	public static function fromBitmap(bitmap:BitmapData, repeat:Bool, smooth:Bool):NanoVGSource
	{
		var source = new NanoVGSource();
		source.bitmap = bitmap;
		source.repeat = repeat;
		source.smooth = smooth;
		return source;
	}
}

/**
	A gradient as Flash has it before its matrix: from -819.2 to 819.2 on the x axis, or a circle of that radius.
**/
@SuppressWarnings("checkstyle:FieldDocComment")
class NanoVGGradient
{
	public var alphas:Array<Float>;
	public var colors:Array<Int>;
	public var focalPoint:Float;
	public var radial:Bool;
	public var ratios:Array<Int>;

	public function new(radial:Bool, colors:Array<Int>, alphas:Array<Float>, ratios:Array<Int>, focalPoint:Float)
	{
		this.radial = radial;
		this.colors = colors;
		this.alphas = alphas;
		this.ratios = ratios;
		this.focalPoint = focalPoint;
	}
}

/**
	Draws paths and text into a BitmapData's texture with NanoVG. Without a context it only keeps the path, for hit tests.
**/
@:access(openfl.display.BitmapData)
@:access(openfl.display3D.Context3D)
@:access(openfl.display3D.backends.bgfx.BGFXContext3D)
@:access(openfl.display3D.textures.TextureBase)
@:access(openfl.text.Font)
@SuppressWarnings("checkstyle:FieldDocComment")
class NanoVGCanvas
{
	// nanovg_bgfx.h and nanovg.h
	private static inline final IMAGE_REPEAT:Int = (1 << 1) | (1 << 2);
	private static inline final IMAGE_PREMULTIPLIED:Int = 1 << 4;
	private static inline final IMAGE_NEAREST:Int = 1 << 5;
	private static inline final IMAGE_NODELETE:Int = 1 << 16;

	private static inline final GRADIENT_SIZE:Int = 256;
	private static inline final HALF:Float = 819.2;

	private static var color:NVGColor;
	private static var fontIDs:Map<String, Int> = new Map();
	private static var fonts:Array<Font> = [];
	private static var gradients:Map<String, BitmapData> = new Map();
	private static var gradientCount:Int = 0;
	private static var nvg:NVGContext;
	private static var nvgOwner:Context3D;
	private static var paint:NVGPaint;

	public var antiAlias:Bool = true;
	public var evenOdd:Bool = true;
	public var lineCap:NVGLineCap = BUTT;
	public var lineJoin:NVGLineCap = MITER;
	public var lineWidth:Float = 1;
	public var miterLimit:Float = 10;

	private var closed:Bool = false;
	private var context:Context3D;
	private var height:Int;
	private var images:Array<Int> = [];
	private var pathStartX:Float = 0;
	private var pathStartY:Float = 0;
	private var hitPaths:Array<Array<Float>> = [];

	// What was drawn into before
	private var lastTexture:TextureBase;
	private var lastDepthStencil:Bool;
	private var lastAntiAlias:Int;
	private var lastSurface:Int;

	public function new() {}

	/**
		Starts drawing into a cleared texture. A stencil is needed to fill anything but text and convex shapes.
	**/
	public function begin(context:Context3D, texture:TextureBase, stencil:Bool):Bool
	{
		if (nvg == null || nvgOwner != context)
		{
			nvg = NVG.create(1, 0);
			nvgOwner = context;
			fontIDs.clear();
			fonts.resize(0);
			gradients.clear();
			gradientCount = 0;
			if (nvg == null) return false;
			color = new NVGColor();
			paint = new NVGPaint();
		}

		this.context = context;
		height = texture.__height;

		var state = context.__state;
		lastTexture = state.renderToTexture;
		lastDepthStencil = state.renderToTextureDepthStencil;
		lastAntiAlias = state.renderToTextureAntiAlias;
		lastSurface = state.renderToTextureSurfaceSelector;

		context.setRenderToTexture(texture, stencil);
		context.__clear(false, 0, 0, 0, 0, 1, 0, stencil ? Context3DClearMask.ALL : Context3DClearMask.COLOR);

		var backend:BGFXContext3D = cast context.__backend;
		NVG.setViewId(nvg, backend.__currentViewId);
		NVG.beginFrame(nvg, texture.__width, texture.__height, 1);
		NVG.save(nvg);
		setMatrix(null);
		return true;
	}

	public function end():Void
	{
		NVG.restore(nvg);
		NVG.endFrame(nvg);

		for (image in images)
		{
			NVG.deleteImage(nvg, image);
		}

		images.resize(0);

		// NanoVG has set its own uniforms and textures
		var backend:BGFXContext3D = cast context.__backend;
		backend.__viewBusy = true;
		BGFXUniformCache.reset();
		backend.setTextures.resize(0);
		backend.__submitProgramUniforms();

		if (lastTexture != null)
		{
			context.setRenderToTexture(lastTexture, lastDepthStencil, lastAntiAlias, lastSurface);
		}
		else
		{
			context.setRenderToBackBuffer();
		}

		lastTexture = null;
		context = null;
	}

	public function setMatrix(matrix:Matrix):Void
	{
		if (context == null) return;

		NVG.resetTransform(nvg);

		// openfl's render textures are bottom up where the origin is at the bottom left, as on OpenGL
		if (context.bgfx.getCaps().originBottomLeft)
		{
			NVG.transform(nvg, 1, 0, 0, -1, 0, height);
		}

		if (matrix != null) transform(matrix);
	}

	public function save():Void
	{
		if (context != null) NVG.save(nvg);
	}

	public function restore():Void
	{
		if (context != null) NVG.restore(nvg);
	}

	public function transform(matrix:Matrix):Void
	{
		if (context != null) NVG.transform(nvg, matrix.a, matrix.b, matrix.c, matrix.d, matrix.tx, matrix.ty);
	}

	public function translate(x:Float, y:Float):Void
	{
		if (context != null) NVG.translate(nvg, x, y);
	}

	public function scale(x:Float, y:Float):Void
	{
		if (context != null) NVG.scale(nvg, x, y);
	}

	public function clipRect(x:Float, y:Float, width:Float, height:Float):Void
	{
		if (context != null) NVG.scissor(nvg, x, y, width, height);
	}

	public function newPath():Void
	{
		closed = false;
		if (context != null) NVG.beginPath(nvg);
		else
			hitPaths = [];
	}

	public function moveTo(x:Float, y:Float):Void
	{
		closed = false;
		pathStartX = x;
		pathStartY = y;

		if (context != null)
		{
			NVG.moveTo(nvg, x, y);
			NVG.pathWinding(nvg, evenOdd ? NVGWinding.EVEN_ODD : NVGWinding.NON_ZERO);
		}
		else
		{
			hitPaths.push([x, y]);
		}
	}

	public function lineTo(x:Float, y:Float):Void
	{
		goOn(x, y);
		if (context != null) NVG.lineTo(nvg, x, y);
		else
		{
			var path = hitPaths[hitPaths.length - 1];
			path.push(x);
			path.push(y);
		}
	}

	public function curveTo(x1:Float, y1:Float, x2:Float, y2:Float, x:Float, y:Float):Void
	{
		goOn(x1, y1);

		if (context != null)
		{
			NVG.bezierTo(nvg, x1, y1, x2, y2, x, y);
			return;
		}

		var path = hitPaths[hitPaths.length - 1];
		var x0 = path[path.length - 2];
		var y0 = path[path.length - 1];

		for (i in 1...17)
		{
			var t = i / 16, s = 1 - t;
			path.push(s * s * s * x0 + 3 * s * s * t * x1 + 3 * s * t * t * x2 + t * t * t * x);
			path.push(s * s * s * y0 + 3 * s * s * t * y1 + 3 * s * t * t * y2 + t * t * t * y);
		}
	}

	public function quadraticCurveTo(cx:Float, cy:Float, x:Float, y:Float):Void
	{
		goOn(cx, cy);

		if (context != null)
		{
			NVG.quadTo(nvg, cx, cy, x, y);
			return;
		}

		var path = hitPaths[hitPaths.length - 1];
		var x0 = path[path.length - 2];
		var y0 = path[path.length - 1];
		curveTo((x0 + 2 * cx) / 3, (y0 + 2 * cy) / 3, (x + 2 * cx) / 3, (y + 2 * cy) / 3, x, y);
	}

	public function rectangle(x:Float, y:Float, width:Float, height:Float):Void
	{
		moveTo(x, y);
		lineTo(x + width, y);
		lineTo(x + width, y + height);
		lineTo(x, y + height);
		closePath();
	}

	public function ellipse(x:Float, y:Float, width:Float, height:Float):Void
	{
		var ox = (width / 2) * 0.5522848;
		var oy = (height / 2) * 0.5522848;
		var xe = x + width;
		var ye = y + height;
		var xm = x + width / 2;
		var ym = y + height / 2;

		moveTo(x, ym);
		curveTo(x, ym - oy, xm - ox, y, xm, y);
		curveTo(xm + ox, y, xe, ym - oy, xe, ym);
		curveTo(xe, ym + oy, xm + ox, ye, xm, ye);
		curveTo(xm - ox, ye, x, ym + oy, x, ym);
	}

	public function closePath():Void
	{
		closed = true;
		if (context != null) NVG.closePath(nvg);
		else if (hitPaths.length > 0)
		{
			var path = hitPaths[hitPaths.length - 1];
			path.push(path[0]);
			path.push(path[1]);
		}
	}

	/**
		Fills the path and keeps it. The current matrix is the one the source is in.
	**/
	public function fill(source:NanoVGSource, alpha:Float = 1):Void
	{
		if (context == null || source == null || !setSource(source, alpha, false)) return;

		NVG.shapeAntiAlias(nvg, antiAlias ? 1 : 0);
		NVG.fill(nvg);
	}

	public function stroke(source:NanoVGSource, alpha:Float = 1):Void
	{
		if (context == null || source == null || !setSource(source, alpha, true)) return;

		NVG.shapeAntiAlias(nvg, antiAlias ? 1 : 0);
		NVG.strokeWidth(nvg, lineWidth);
		NVG.lineCap(nvg, lineCap);
		NVG.lineJoin(nvg, lineJoin);
		NVG.miterLimit(nvg, miterLimit);
		NVG.stroke(nvg);
	}

	/**
		Draws glyphs, the index, x and y of each.
	**/
	public function glyphs(font:Font, size:Float, aliased:Bool, color:Int, data:Float32Array, count:Int):Void
	{
		if (context == null || font == null || font.src == null || count < 1) return;

		var index = fonts.indexOf(font);
		if (index == -1) index = fonts.push(font) - 1;

		var name = index + (aliased ? "a" : "");
		var id = fontIDs.get(name);

		if (id == null)
		{
			id = NVG.createFont(nvg, name, font, aliased ? NVGFontHinting.NONE_ALIASED : NVGFontHinting.LIGHT);
			fontIDs.set(name, id);
		}

		if (id < 0) return;

		setColor(color, 1);
		NVG.fillColor(nvg, NanoVGCanvas.color);
		NVG.fontFaceId(nvg, id);
		NVG.fontSize(nvg, size);
		NVG.glyphs(nvg, data, count);
	}

	public function inFill(x:Float, y:Float):Bool
	{
		var winding = 0;

		for (path in hitPaths)
		{
			var i = 0;

			while (i < path.length)
			{
				var next = i + 2 < path.length ? i + 2 : 0;
				var ax = path[i], ay = path[i + 1], bx = path[next], by = path[next + 1];
				if ((ay <= y) != (by <= y) && ax + (y - ay) * (bx - ax) / (by - ay) > x) winding += by > ay ? 1 : -1;
				i += 2;
			}
		}

		return evenOdd ? winding & 1 != 0 : winding != 0;
	}

	public function inStroke(x:Float, y:Float):Bool
	{
		var limit = lineWidth * lineWidth / 4;

		for (path in hitPaths)
		{
			var i = 0;

			while (i + 3 < path.length)
			{
				var ax = path[i], ay = path[i + 1], dx = path[i + 2] - ax, dy = path[i + 3] - ay;
				var length = dx * dx + dy * dy;
				var t = length > 0 ? ((x - ax) * dx + (y - ay) * dy) / length : 0;
				t = t < 0 ? 0 : t > 1 ? 1 : t;
				var px = ax + dx * t - x, py = ay + dy * t - y;
				if (px * px + py * py <= limit) return true;
				i += 2;
			}
		}

		return false;
	}

	// A line after a closed path starts where that path did
	private function goOn(x:Float, y:Float):Void
	{
		if (closed) moveTo(pathStartX, pathStartY);
		else if (context == null && hitPaths.length == 0) moveTo(x, y);
	}

	private function setColor(rgb:Int, alpha:Float):Void
	{
		color.r = ((rgb >> 16) & 0xFF) / 0xFF;
		color.g = ((rgb >> 8) & 0xFF) / 0xFF;
		color.b = (rgb & 0xFF) / 0xFF;
		color.a = alpha;
	}

	private function applyMatrix(matrix:Matrix):Void
	{
		if (matrix == null) return;

		var x = paint.xform;
		var a = x[0], b = x[1], c = x[2], d = x[3], tx = x[4], ty = x[5];
		x[0] = a * matrix.a + b * matrix.c;
		x[1] = a * matrix.b + b * matrix.d;
		x[2] = c * matrix.a + d * matrix.c;
		x[3] = c * matrix.b + d * matrix.d;
		x[4] = tx * matrix.a + ty * matrix.c + matrix.tx;
		x[5] = tx * matrix.b + ty * matrix.d + matrix.ty;
	}

	private function setSource(source:NanoVGSource, alpha:Float, stroke:Bool):Bool
	{
		if (source.bitmap == null && source.gradient == null)
		{
			setColor(source.color, source.alpha * alpha);
			if (stroke) NVG.strokeColor(nvg, color);
			else
				NVG.fillColor(nvg, color);
			return true;
		}

		var gradient = source.gradient;
		if (gradient != null && gradient.colors.length == 0) return false;

		if (gradient != null && isSimple(gradient))
		{
			var last = gradient.colors.length - 1;
			var from = gradient.ratios[0] / 0xFF;
			var to = gradient.ratios[last] / 0xFF;
			var inner = colorAt(gradient, 0, source.alpha * alpha);
			var outer = colorAt(gradient, last, source.alpha * alpha);

			if (gradient.radial) paint = NVG.radialGradient(nvg, 0, 0, from * HALF, to * HALF, inner, outer);
			else
				paint = NVG.linearGradient(nvg, (from * 2 - 1) * HALF, 0, (to * 2 - 1) * HALF, 0, inner, outer);

			applyMatrix(source.matrix);
			if (stroke) NVG.strokePaint(nvg, paint);
			else
				NVG.fillPaint(nvg, paint);
			return true;
		}

		var bitmap = gradient != null ? gradients.get(gradientKey(gradient)) : source.bitmap;
		if (bitmap == null) return false;

		var texture = bitmap.getTexture(context);
		if (texture == null || texture.__textureID == null) return false;

		var flags = IMAGE_PREMULTIPLIED | IMAGE_NODELETE;
		if (source.repeat) flags |= IMAGE_REPEAT;
		if (!source.smooth) flags |= IMAGE_NEAREST;

		var image = NVG.createBgfxTexture(nvg, texture.__textureID, bitmap.width, bitmap.height, flags);
		images.push(image);

		setColor(0xFFFFFF, source.alpha * alpha);

		var extentX:Float = bitmap.width;
		var extentY:Float = bitmap.height;

		paint.xform[0] = paint.xform[3] = 1;
		paint.xform[1] = paint.xform[2] = paint.xform[4] = paint.xform[5] = 0;

		if (gradient != null)
		{
			// The centers of the first and the last pixel are at -HALF and HALF
			extentX = 2 * HALF * bitmap.width / (bitmap.width - 1);
			extentY = extentX;
			paint.xform[4] = paint.xform[5] = -extentX / 2;
		}

		applyMatrix(source.matrix);
		paint.extent[0] = extentX;
		paint.extent[1] = extentY;
		paint.innerColor = color;
		paint.outerColor = color;
		paint.image = image;

		if (stroke) NVG.strokePaint(nvg, paint);
		else
			NVG.fillPaint(nvg, paint);
		return true;
	}

	private static function gradientKey(gradient:NanoVGGradient):String
	{
		return '${gradient.radial}|${gradient.colors}|${gradient.alphas}|${gradient.ratios}|${gradient.radial ? gradient.focalPoint : 0}';
	}

	private static inline function isSimple(gradient:NanoVGGradient):Bool
	{
		return gradient.colors.length <= 2 && (!gradient.radial || gradient.focalPoint == 0);
	}

	/**
		NanoVG's own gradients have two colors and no focal point. Others are drawn into a texture out of those,
		which has to be done before begin.
	**/
	public static function prepareGradient(context:Context3D, gradient:NanoVGGradient):Void
	{
		if (gradient.colors.length == 0 || isSimple(gradient)) return;

		var key = gradientKey(gradient);
		if (gradients.exists(key)) return;

		if (gradientCount >= 64)
		{
			gradients.clear();
			gradientCount = 0;
		}

		var size = GRADIENT_SIZE;
		var texture = context.createRectangleTexture(size, gradient.radial ? size : 1, BGRA, true);
		var canvas = new NanoVGCanvas();
		if (!canvas.begin(context, texture, true)) return;

		canvas.drawGradient(gradient, size);
		canvas.end();

		gradients.set(key, BitmapData.fromTexture(texture, false));
		gradientCount++;
	}

	// 0 to 1 lies between the centers of the first and the last pixel
	private function drawGradient(gradient:NanoVGGradient, size:Int):Void
	{
		var last = gradient.colors.length - 1;
		antiAlias = false;

		// Each part replaces what is there, and is a pixel sharp: the colors on both sides of an edge are the same
		NVG.globalCompositeOperation(nvg, NVGCompositeOperation.COPY);

		if (!gradient.radial)
		{
			for (i in 0...last)
			{
				var from = 0.5 + gradient.ratios[i] / 0xFF * (size - 1);
				var to = 0.5 + gradient.ratios[i + 1] / 0xFF * (size - 1);
				var left = i == 0 ? 0 : from;
				var right = i == last - 1 ? size : to;
				if (right <= left) continue;

				newPath();
				rectangle(left, 0, right - left, 1);
				paint = NVG.linearGradient(nvg, from, 0, to, 0, colorAt(gradient, i), colorAt(gradient, i + 1));
				fillPaint();
			}

			return;
		}

		var center = size / 2;
		var radius = (size - 1) / 2;

		newPath();
		rectangle(0, 0, size, size);
		NVG.fillColor(nvg, colorAt(gradient, last));
		NVG.shapeAntiAlias(nvg, 0);
		NVG.fill(nvg);

		if (gradient.focalPoint == 0)
		{
			var i = last;

			while (--i >= 0)
			{
				var from = gradient.ratios[i] / 0xFF * radius;
				var to = gradient.ratios[i + 1] / 0xFF * radius;
				if (to <= 0) continue;

				newPath();
				ellipse(center - to, center - to, to * 2, to * 2);
				paint = NVG.radialGradient(nvg, center, center, from, to, colorAt(gradient, i), colorAt(gradient, i + 1));
				fillPaint();
			}

			return;
		}

		// The circles get smaller towards the focal point
		var steps = 128;
		var step = steps;

		while (--step >= 0)
		{
			var t = (step + 1) / steps;
			var x = center + gradient.focalPoint * (1 - t) * radius;

			newPath();
			ellipse(x - t * radius, center - t * radius, t * radius * 2, t * radius * 2);
			NVG.fillColor(nvg, colorBetween(gradient, (step + 0.5) / steps));
			NVG.fill(nvg);
		}
	}

	private function fillPaint():Void
	{
		NVG.fillPaint(nvg, paint);
		NVG.shapeAntiAlias(nvg, antiAlias ? 1 : 0);
		NVG.fill(nvg);
	}

	private static function colorAt(gradient:NanoVGGradient, index:Int, alpha:Float = 1):NVGColor
	{
		var color = new NVGColor();
		var rgb = gradient.colors[index];
		color.r = ((rgb >> 16) & 0xFF) / 0xFF;
		color.g = ((rgb >> 8) & 0xFF) / 0xFF;
		color.b = (rgb & 0xFF) / 0xFF;
		color.a = gradient.alphas[index] * alpha;
		return color;
	}

	private static function colorBetween(gradient:NanoVGGradient, t:Float):NVGColor
	{
		var last = gradient.colors.length - 1;
		var next = 0;
		while (next <= last && gradient.ratios[next] <= t * 0xFF) next++;

		var from = colorAt(gradient, next > 0 ? next - 1 : 0);
		if (next == 0 || next > last) return from;

		var to = colorAt(gradient, next);
		var f = (t * 0xFF - gradient.ratios[next - 1]) / (gradient.ratios[next] - gradient.ratios[next - 1]);
		from.r += (to.r - from.r) * f;
		from.g += (to.g - from.g) * f;
		from.b += (to.b - from.b) * f;
		from.a += (to.a - from.a) * f;
		return from;
	}
}
