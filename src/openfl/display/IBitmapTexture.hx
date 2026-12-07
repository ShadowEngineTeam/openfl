package openfl.display;

/** The resizable GPU storage of a bitmap render target. */
interface IBitmapTexture
{
	/** Reallocates the texture when its dimensions change. Discards the previous pixels. */
	public function resize2D(width:Int, height:Int):Void;
}
