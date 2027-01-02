package openfl.display3D.textures;

import haxe.Int64;
import lime.graphics.Image;
import lime.graphics.ImageBuffer;
import lime.graphics.RenderContext;
import lime.graphics.bgfx.BGFXMemoryRef;
#if emscripten
import lime.graphics.BGFXRenderContext;
import lime.graphics.bgfx.BGFXCaps;
import lime.graphics.bgfx.BGFXRendererType;
import lime.graphics.bgfx.BGFXTextureInfo;
#end
import lime.graphics.bgfx.BGFXTexture;
import lime.graphics.bgfx.BGFXTextureFormat;
import lime.utils.ArrayBufferView;
import lime.utils.Log;
import lime.utils.UInt8Array;
import openfl.utils.ByteArray;
import openfl.display.BitmapData;
import openfl.display._internal.SamplerState;
import openfl.display3D.Context3DTextureFormat;
import openfl.errors.Error;
import openfl.events.EventDispatcher;

/**
	The TextureBase class is the base class for Context3D texture objects.

	**Note:** You cannot create your own texture classes using TextureBase. To add
	functionality to a texture class, extend either Texture or CubeTexture instead.
**/
@:access(openfl.display._internal.SamplerState)
@:access(openfl.display3D.Context3D)
@:access(openfl.display.BitmapData)
@:access(openfl.display.Stage)
class TextureBase extends EventDispatcher
{
	@:noCompletion private static var __supportsBGRA:Null<Bool> = null;
	@:noCompletion private static var __textureFormat:Int;
	@:noCompletion private static var __textureInternalFormat:Int;
	@:noCompletion private static var __bgfxBlankTexture:UInt8Array;

	@:noCompletion private var __context:Context3D;
	@:noCompletion private var __framebuffer:Dynamic;
	@:noCompletion private var __depthTextureID:BGFXTexture;
	@:noCompletion private var __memoryWidth:Int = -1;
	@:noCompletion private var __memoryHeight:Int = -1;
	@:noCompletion private var __memoryFormat:Int = -1;
	@:noCompletion private var __memoryInternalFormat:Int = -1;
	@:noCompletion private var __width:Int;
	@:noCompletion private var __height:Int;
	@:noCompletion private var __format:Int;
	@:noCompletion private var __internalFormat:Int;
	@:noCompletion private var __memoryUsage:Int;
	@:noCompletion private var __optimizeForRenderToTexture:Bool;
	@:noCompletion private var __optimizeForBackbuffer:Bool;
	@:noCompletion private var __bgfxNeedsClear:Bool = false;
	@:noCompletion private var __premultiplyAlpha:Bool;
	@:noCompletion private var __samplerState:SamplerState;
	@:noCompletion private var __streamingLevels:Int;
	@:noCompletion private var __textureContext:RenderContext;
	@:noCompletion private var __textureID:Dynamic;
	@:noCompletion private var __samplerStateFlags:Int;
	@:noCompletion private var __textureFlags:Int64;

	@:noCompletion private function new(context:Context3D, ?format:Context3DTextureFormat)
	{
		super();

		__context = context;

		var bgfx = __context.bgfx;
		__textureContext = __context.__context;

		if (__supportsBGRA == null)
		{
			var bgraFormat = bgfx.getCaps().formats[BGFXTextureFormat.BGRA8];
			if ((bgraFormat & bgfx.CAPS_FORMAT_TEXTURE_2D) != 0)
			{
				__supportsBGRA = true;
				__textureFormat = BGFXTextureFormat.BGRA8;
				__textureInternalFormat = BGFXTextureFormat.BGRA8;
			}
			else
			{
				__supportsBGRA = false;
				__textureFormat = BGFXTextureFormat.RGBA8;
				__textureInternalFormat = BGFXTextureFormat.RGBA8;
			}
		}

		if (format == null)
		{
			__internalFormat = __textureInternalFormat;
			__format = __textureFormat;
		}
		else
		{
			switch (format)
			{
				case RGB:
					__internalFormat = BGFXTextureFormat.RGB8;
					__format = BGFXTextureFormat.RGB8;
				case BGRA:
					__internalFormat = __textureInternalFormat;
					__format = __textureFormat;
				case RGBA:
					__internalFormat = BGFXTextureFormat.RGBA8;
					__format = BGFXTextureFormat.RGBA8;
				case R:
					__internalFormat = BGFXTextureFormat.R8;
					__format = BGFXTextureFormat.R8;
			}
		}
	}

	/**
		Frees all GPU resources associated with this texture. After disposal, calling
		`upload()` or rendering with this object fails.
	**/
	public function dispose():Void
	{
		var bgfx = __context.bgfx;

		__destroyBGFXFramebuffer();

		if (__textureID != null)
		{
			bgfx.destroyTexture(__textureID);
			__textureID = null;
			// Approximate the queued GPU allocation using RGBA bytes.
			__context.__queueTextureDestroy(__width * __height * 4);
		}
	}

	@:noCompletion private function __destroyBGFXFramebuffer():Void
	{
		var bgfx = __context.bgfx;

		if (__framebuffer != null)
		{
			bgfx.destroyFrameBuffer(__framebuffer);
			__framebuffer = null;
		}

		if (__depthTextureID != null)
		{
			bgfx.destroyTexture(__depthTextureID);
			__depthTextureID = null;
		}
	}

	@:noCompletion private function __getFramebuffer(enableDepthAndStencil:Bool, antiAlias:Int, surfaceSelector:Int):Dynamic
	{
		var bgfx = __context.bgfx;

		if (__framebuffer != null && enableDepthAndStencil && __depthTextureID == null) __destroyBGFXFramebuffer();

		if (__framebuffer == null)
		{
			if (__textureID == null || __textureFlags & bgfx.TEXTURE_RT == 0)
			{
				if (__textureID != null)
				{
					bgfx.destroyTexture(__textureID);
					__textureID = null;
				}

				__textureFlags = bgfx.TEXTURE_RT | bgfx.TEXTURE_BLIT_DST;

				__bgfxNeedsClear = !__optimizeForBackbuffer;
				__textureID = bgfx.createTexture2D(__width, __height, false, 1, __internalFormat, __textureFlags,
					__bgfxNeedsClear ? null : __createBlankTexture(__width, __height, __internalFormat));
			}

			if (__textureID == null)
			{
				Log.warn('Failed to create a ${__width}x${__height} render texture');
				return null;
			}

			var textures:Array<BGFXTexture> = [__textureID];

			if (enableDepthAndStencil)
			{
				__depthTextureID = bgfx.createTexture2D(__width, __height, false, 1, __context.__bgfxDepthFormat, bgfx.TEXTURE_RT_WRITE_ONLY);
				if (__depthTextureID != null) textures.push(__depthTextureID);
			}

			__framebuffer = bgfx.createFrameBufferFromTextures(textures, false);
			if (__framebuffer == null) Log.warn('Failed to create a ${__width}x${__height} frame buffer');
			else if (__bgfxNeedsClear)
			{
				__bgfxNeedsClear = false;
				__context.__clearRenderTarget(__framebuffer, __width, __height);
			}
		}

		return __framebuffer;
	}

	@:noCompletion private function __getImage(bitmapData:BitmapData):Image
	{
		var image = bitmapData.image;

		if (!bitmapData.__isValid || image == null)
		{
			return null;
		}

		if (#if openfl_power_of_two !image.powerOfTwo || #end (!image.premultiplied && image.transparent))
		{
			image = image.clone();
			image.premultiplied = true;
			#if openfl_power_of_two
			image.powerOfTwo = true;
			#end
		}

		return image;
	}

	@:noCompletion private function __getTexture():Dynamic
	{
		return __textureID;
	}

	@:noCompletion private function __setSamplerState(state:SamplerState):Bool
	{
		if (!state.equals(__samplerState))
		{
			var bgfx = __context.bgfx;
			__samplerStateFlags = 0;

			switch (state.wrap)
			{
				case CLAMP:
					__samplerStateFlags |= bgfx.SAMPLER_U_CLAMP | bgfx.SAMPLER_V_CLAMP;
				case CLAMP_U_REPEAT_V:
					__samplerStateFlags |= bgfx.SAMPLER_U_CLAMP;
				case REPEAT_U_CLAMP_V:
					__samplerStateFlags |= bgfx.SAMPLER_V_CLAMP;
				case REPEAT: // nothing
			}

			if (state.filter == NEAREST) __samplerStateFlags |= bgfx.SAMPLER_MAG_POINT | bgfx.SAMPLER_MIN_POINT;

			switch (state.mipfilter)
			{
				case MIPNEAREST:
					__samplerStateFlags |= bgfx.SAMPLER_MIP_POINT;
				case MIPLINEAR, MIPNONE: // nothin
			}

			if (__samplerState == null) __samplerState = state.clone();
			__samplerState.copyFrom(state);

			return true;
		}

		return false;
	}

	/**
		Decodes the pixels of a compressed texture from the file it was made from, for reading them on the CPU.
		@return The pixels, or null if this texture is not compressed or `data` does not hold them
	**/
	@:noCompletion private function __decodeToImage(data:ByteArray):Image
	{
		return null;
	}

	// What the one channel of a BC4 texture stands for: 0 none, or "W" white, "K" black, "G" gray
	@:noCompletion private var __channel:Int = 0;

	@:noCompletion private function __decodeBlocksToImage(data:ByteArray, offset:Int, size:Int, format:BGFXTextureFormat):Image
	{
		if (data == null || __width <= 0 || __height <= 0 || offset + size > data.length) return null;

		var pixels = new UInt8Array(__width * __height * 4);
		var bytes:haxe.io.Bytes = cast data;
		if (!__context.bgfx.decodeToRGBA8(new UInt8Array(bytes, offset, size), __width, __height, format, pixels)) return null;

		if (__channel != 0)
		{
			for (i in 0...__width * __height)
			{
				final p:Int = i * 4;
				// The decoder puts the channel in one of the color bytes and zeroes the others
				var v:Int = pixels[p];
				if (pixels[p + 1] > v) v = pixels[p + 1];
				if (pixels[p + 2] > v) v = pixels[p + 2];
				final color:Int = __channel == "K".code ? 0 : v;
				pixels[p] = color;
				pixels[p + 1] = color;
				pixels[p + 2] = color;
				pixels[p + 3] = __channel == "G".code ? 255 : v;
			}
		}

		var image = new Image(new ImageBuffer(pixels, __width, __height, 32, RGBA32));
		image.transparent = true;
		return image;
	}

	#if emscripten
	@:noCompletion private function __uploadWebCompressedTexture(data:ByteArray, offset:Int, size:Int, format:BGFXTextureFormat, srgb:Bool,
			blockWidth:Int, blockHeight:Int, isASTC:Bool):Bool
	{
		final bgfx:BGFXRenderContext = __context.bgfx;
		final caps:BGFXCaps = bgfx.getCaps();
		final maxSize:Int = caps.limits.maxTextureSize;
		if (data == null || format == BGFXTextureFormat.Unknown || __width <= 0 || __height <= 0 || __width > maxSize || __height > maxSize
			|| size <= 0 || size > data.length - offset)
			return false;

		final info:BGFXTextureInfo = bgfx.calcTextureSize(__width, __height, 1, false, false, 1, format);
		if (info == null || size < info.storageSize) return false;

		final bytes:haxe.io.Bytes = cast data;
		var pixels:UInt8Array = new UInt8Array(bytes, offset, size);
		var uploadFormat:BGFXTextureFormat = format;
		final supported:Bool = (caps.formats[format] & (srgb ? bgfx.CAPS_FORMAT_TEXTURE_2D_SRGB : bgfx.CAPS_FORMAT_TEXTURE_2D)) != 0;
		// WebGPU and WebGL's BC extensions require aligned base levels
		final requiresAlignment:Bool = caps.rendererType == BGFXRendererType.WEBGPU || !isASTC;
		final aligned:Bool = __width % blockWidth == 0 && __height % blockHeight == 0;
		if (supported && requiresAlignment && !aligned && !srgb && __uploadUnalignedTexture(pixels, format, blockWidth, blockHeight)) return true;

		if (!supported || (requiresAlignment && !aligned))
		{
			final decodedSize:Float = __width * 4.0 * __height;
			if (decodedSize > 0x7FFFFFFF) return false;

			final decoded:UInt8Array = new UInt8Array(Std.int(decodedSize));
			if (!bgfx.decodeToRGBA8(pixels, __width, __height, format, decoded)) return false;

			pixels = decoded;
			uploadFormat = BGFXTextureFormat.RGBA8;
		}

		final flags:Int64 = srgb ? bgfx.TEXTURE_SRGB : Int64.make(0, 0);
		final texture:BGFXTexture = bgfx.createTexture2D(__width, __height, false, 1, uploadFormat, flags, bgfx.copy(pixels));
		if (texture == null) return false;

		dispose();
		__textureFlags = flags;
		__format = uploadFormat;
		__internalFormat = uploadFormat;
		__textureID = texture;
		__memoryUsage = pixels.length;
		return true;
	}

	// Uploads the whole blocks to a texture of their size, and has the GPU copy the image out of it
	@:noCompletion private function __uploadUnalignedTexture(pixels:UInt8Array, format:BGFXTextureFormat, blockWidth:Int, blockHeight:Int):Bool
	{
		final bgfx:BGFXRenderContext = __context.bgfx;
		final maxSize:Int = bgfx.getCaps().limits.maxTextureSize;

		final blocks:TextureBase = new TextureBase(__context);
		blocks.__width = Math.ceil(__width / blockWidth) * blockWidth;
		blocks.__height = Math.ceil(__height / blockHeight) * blockHeight;
		if (blocks.__width > maxSize || blocks.__height > maxSize) return false;

		blocks.__textureID = bgfx.createTexture2D(blocks.__width, blocks.__height, false, 1, format, Int64.make(0, 0), bgfx.copy(pixels));
		if (blocks.__textureID == null) return false;

		dispose();
		__format = BGFXTextureFormat.RGBA8;
		__internalFormat = BGFXTextureFormat.RGBA8;
		__memoryUsage = __width * __height * 4;

		final copied:Bool = __getFramebuffer(false, 0, 0) != null && __context.__blitTexture(this, blocks, __width, __height);
		blocks.dispose();

		// There are only so many framebuffers, and nothing else is drawn into this one
		if (copied) __destroyBGFXFramebuffer();
		else dispose();
		return copied;
	}
	#end

	@:noCompletion private function __uploadFromImage(image:Image):Void
	{
		var bgfx = __context.bgfx;
		var format:Int;

		if (image.buffer.bitsPerPixel == 1) format = BGFXTextureFormat.R8;
		else
		{
			// Converts a copy, the image keeps its own format
			if (image.buffer.format != RGBA32 && (image.buffer.format != BGRA32 || __supportsBGRA != true))
			{
				image = image.clone();
				image.format = RGBA32;
			}

			format = image.buffer.format == RGBA32 ? BGFXTextureFormat.RGBA8 : BGFXTextureFormat.BGRA8;
		}

		var flags:Int64 = Int64.make(0, 0);
		if (__optimizeForRenderToTexture)
		{
			flags |= bgfx.TEXTURE_RT;
		}

		if (__textureID != null && flags != __textureFlags)
		{
			__destroyBGFXFramebuffer();
			bgfx.destroyTexture(__textureID);
			__textureID = null;
		}

		__textureFlags = flags;
		__uploadTexture2D(0, image.buffer.width, image.buffer.height, format, format, image.buffer.data);

		__memoryUsage = image.data.byteLength;
	}

	@:noCompletion private function __uploadTexture2D(target:Int, width:Int, height:Int, internalFormat:Int, format:Int, data:ArrayBufferView):Void
	{
		var bgfx = __context.bgfx;

		if (__memoryWidth == width
			&& __memoryHeight == height
			&& __memoryFormat == format
			&& __memoryInternalFormat == internalFormat
			&& __textureID != null)
		{
			bgfx.updateTexture2D(__textureID, 0, 0, 0, 0, width, height, bgfx.copy(data));
			if (data != null) __bgfxNeedsClear = false;
		}
		else
		{
			var isRenderTarget = __textureFlags & bgfx.TEXTURE_RT != 0;
			__bgfxNeedsClear = data == null && isRenderTarget && !__optimizeForBackbuffer;
			__textureID = bgfx.createTexture2D(width, height, false, 1, format, __textureFlags,
				data != null ? bgfx.copy(data) : (isRenderTarget && !__bgfxNeedsClear ? __createBlankTexture(width, height, format) : null));

			__memoryWidth = width;
			__memoryHeight = height;
			__memoryFormat = format;
			__memoryInternalFormat = internalFormat;
		}
	}

	@:noCompletion private function __createBlankTexture(width:Int, height:Int, format:BGFXTextureFormat):BGFXMemoryRef
	{
		var bgfx = __context.bgfx;
		var info = bgfx.calcTextureSize(width, height, 1, false, false, 1, format);
		if (info == null || info.storageSize <= 0) return null;

		if (__bgfxBlankTexture == null
			|| __bgfxBlankTexture.length < info.storageSize) __bgfxBlankTexture = new UInt8Array(info.storageSize);

		return bgfx.copy(__bgfxBlankTexture, info.storageSize);
	}
}
