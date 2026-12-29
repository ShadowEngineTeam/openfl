package openfl.display._internal;

/**
	What a BitmapData looks like while it is only made of filled rectangles, or what still has to be filled on top of its
	texture. The GPU fills them all at once when the bitmap is shown, and nothing has to be read back to know its pixels.
**/
@SuppressWarnings("checkstyle:FieldDocComment")
class BitmapPaint
{
	/** Past this many a bitmap is better off with pixels. **/
	public static inline var MAX_FILLS:Int = 8192;

	/** Left, top, right, bottom and ARGB color of each fill. **/
	public var fills:Array<Int>;

	/** How far into `fills` the texture is. **/
	public var position:Int = 0;

	/** The first fill covers the bitmap. Otherwise they go over what was drawn into the texture. **/
	public var solid:Bool;

	public var full(get, never):Bool;

	public function new(solid:Bool)
	{
		this.solid = solid;
		fills = [];
	}

	public static function fromColor(width:Int, height:Int, color:Int):BitmapPaint
	{
		var paint = new BitmapPaint(true);
		paint.add(0, 0, width, height, color);
		return paint;
	}

	public function add(left:Int, top:Int, right:Int, bottom:Int, color:Int):Void
	{
		var last = fills.length - 5;

		// Pixels set one after another make up a line
		if (last >= position && last >= (solid ? 5 : 0) && fills[last + 4] == color)
		{
			if (fills[last + 1] == top && fills[last + 3] == bottom && fills[last + 2] == left)
			{
				fills[last + 2] = right;
				return;
			}
			if (fills[last] == left && fills[last + 2] == right && fills[last + 3] == top)
			{
				fills[last + 3] = bottom;
				return;
			}
		}

		fills.push(left);
		fills.push(top);
		fills.push(right);
		fills.push(bottom);
		fills.push(color);
	}

	public function clone():BitmapPaint
	{
		var paint = new BitmapPaint(solid);
		paint.fills = fills.copy();
		return paint;
	}

	/** Whether every pixel is opaque, so it can go over others as it is. **/
	public function isOpaque():Bool
	{
		var i = 4;
		while (i < fills.length)
		{
			if (fills[i] >>> 24 != 0xFF) return false;
			i += 5;
		}
		return true;
	}

	private inline function get_full():Bool
	{
		return fills.length >= MAX_FILLS * 5;
	}
}
