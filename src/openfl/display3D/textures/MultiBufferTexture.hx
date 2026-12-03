package openfl.display3D.textures;

import lime.graphics.bgfx.BGFXTexture;
import lime.graphics.bgfx.BGFXTextureFormat;
import lime.utils.Log;

@:access(openfl.display3D.Context3D)
@:access(openfl.display.Stage)
class MultiBufferTexture extends TextureBase
{
	public var buffers:Array<Dynamic> = [];
	public var textures:Array<Dynamic> = [];
	public var scales:Array<Float> = [];

	public function new(context:Context3D, width:Int, height:Int, formats:Array<Context3DTextureFormat>, ?scales:Array<Float>)
	{
		super(context);

		this.scales = scales ?? [1.0, 1.0];

		__width = width;
		__height = height;
		__optimizeForRenderToTexture = true;

		var bgfx = context.bgfx;

		if (__textureID != null)
		{
			bgfx.destroyTexture(__textureID);
			__textureID = null;
		}

		__textureFlags = bgfx.TEXTURE_RT;

		for (i => format in formats)
		{
			final bgfxFormat = context3DFormatToBGFXFormat(format);
			final texture = bgfx.createTexture2D(__width, __height, false, 1, bgfxFormat, bgfx.TEXTURE_RT,
				__createBlankTexture(__width, __height, bgfxFormat));

			textures.push(texture);

			if (i == 0)
			{
				__textureID = texture;
				__format = bgfxFormat;
				__internalFormat = bgfxFormat;
			}
		}
	}

	@:noCompletion private override function __getFramebuffer(enableDepthAndStencil:Bool, antiAlias:Int, surfaceSelector:Int):Dynamic
	{
		var bgfx = __context.bgfx;

		if (__framebuffer != null && enableDepthAndStencil && __depthTextureID == null) __destroyBGFXFramebuffer();

		if (__framebuffer == null)
		{
			var attachments:Array<BGFXTexture> = [];

			for (texture in textures)
			{
				attachments.push(texture);
			}

			if (enableDepthAndStencil)
			{
				__depthTextureID = bgfx.createTexture2D(__width, __height, false, 1, __context.__bgfxDepthFormat, bgfx.TEXTURE_RT_WRITE_ONLY);
				if (__depthTextureID != null) attachments.push(__depthTextureID);
			}

			__framebuffer = bgfx.createFrameBufferFromTextures(attachments, false);
			if (__framebuffer == null) Log.warn('Failed to create a ${__width}x${__height} frame buffer');

			__textureID = textures[0];
		}

		return __framebuffer;
	}

	public override function dispose():Void
	{
		var bgfx = __context.bgfx;

		__destroyBGFXFramebuffer();

		for (i in 1...textures.length)
		{
			if (textures[i] != null) bgfx.destroyTexture(textures[i]);
		}

		textures = [];

		super.dispose();
	}

	public function withAttachment(i:Int, fun:Void->Void):Void
	{
		var previousTexture = __textureID;

		__textureID = textures[i];

		fun();

		__textureID = previousTexture;
	}

	@:noCompletion private function context3DFormatToBGFXFormat(f:Context3DTextureFormat):BGFXTextureFormat
	{
		return switch (f)
		{
			case RGB: BGFXTextureFormat.RGB8;
			case BGRA: TextureBase.__supportsBGRA == true ? BGFXTextureFormat.BGRA8 : BGFXTextureFormat.RGBA8;
			case RGBA: BGFXTextureFormat.RGBA8;
			case R: BGFXTextureFormat.R8;
		}
	}
}
