package openfl.display;

import openfl.display3D.Context3D;
import openfl.display3D._internal.ShaderCache;
import openfl.geom.ColorTransform;
import openfl.geom.Matrix;

/** GPU operations for the stage's 2D display list and offscreen bitmaps. */
@:allow(openfl.display.Stage)
@:access(openfl.display.BitmapData)
@:access(openfl.display.Context3DRenderer)
@:access(openfl.display.DisplayObject)
@:access(openfl.display.DisplayObjectRenderer)
@:access(openfl.display.Shader)
@:access(openfl.display3D.Context3D)
@:access(openfl.geom.ColorTransform)
class Context2D
{
	private final device:Context3D;
	private var bitmapRenderer:Context3DRenderer;

	private function new(device:Context3D)
	{
		this.device = device;
	}

	/** Draws the source relative to a display object's transform, alpha and color. */
	public function drawToBitmap(target:BitmapData, source:DisplayObject, relativeTo:DisplayObject, transform:Matrix, smoothing:Bool = false):Void
	{
		if (bitmapRenderer == null)
		{
			bitmapRenderer = new Context3DRenderer(device);
			bitmapRenderer.__worldTransform = new Matrix();
			bitmapRenderer.__worldColorTransform = new ColorTransform();
		}

		bitmapRenderer.__cleanup();
		bitmapRenderer.setShader(bitmapRenderer.__defaultShader);
		bitmapRenderer.__allowSmoothing = smoothing;
		bitmapRenderer.__pixelRatio = device.__stage.window.scale;
		bitmapRenderer.__worldAlpha = 1 / relativeTo.__worldAlpha;
		bitmapRenderer.__worldTransform.copyFrom(relativeTo.__renderTransform);
		bitmapRenderer.__worldTransform.invert();
		bitmapRenderer.__worldTransform.concat(transform);
		bitmapRenderer.__worldColorTransform.__copyFrom(relativeTo.__worldColorTransform);
		bitmapRenderer.__worldColorTransform.__invert();
		bitmapRenderer.__setRenderTarget(target);
		target.__drawGL(source, bitmapRenderer);
	}

	public function getDeviceName():String
	{
		return device.bgfx.getDeviceName();
	}

	public function getRendererName():String
	{
		return device.bgfx.getRendererName(device.bgfx.getCaps().rendererType);
	}

	public function showRendererStats(show:Bool):Void
	{
		device.bgfx.setDebug(show ? device.bgfx.DEBUG_STATS : 0);
	}

	public static var shaderCacheEnabled(get, never):Bool;

	private static inline function get_shaderCacheEnabled():Bool
	{
		return ShaderCache.enabled;
	}

	/** Gets the same sources the display renderer submits to the shader compiler. */
	public function getShaderSources(shader:Shader):{vertex:String, fragment:String}
	{
		return {vertex: shader.glVertexSource, fragment: shader.__fragmentSourceForProgram()};
	}

	public function isShaderCached(vertex:String, fragment:String):Bool
	{
		return ShaderCache.exists(ShaderCache.getKey(device.bgfx, vertex, fragment, true))
			&& ShaderCache.exists(ShaderCache.getKey(device.bgfx, vertex, fragment, false));
	}

	public function precompileShader(vertex:String, fragment:String):Null<String>
	{
		return ShaderCache.precompile(device.bgfx, vertex, fragment);
	}
}
