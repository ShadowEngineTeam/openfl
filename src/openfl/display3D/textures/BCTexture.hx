package openfl.display3D.textures;

#if !flash
import haxe.Int64;
import haxe.io.Bytes;
import lime.graphics.bgfx.BGFXRendererType;
import lime.graphics.bgfx.BGFXTextureFormat;
import openfl.utils._internal.UInt8Array;
import openfl.utils.ByteArray;
import openfl.Lib;
import openfl.display._internal.SamplerState;
import openfl.display3D.Context3D;

/**
	The BCTexture class represents a 2-dimensional compressed BCn texture uploaded to a rendering context.

	Defines a 2D texture for use during rendering.

	BCTexture cannot be instantiated directly. Create instances by using Context3D
	`createBCTexture()` method.
**/
#if !openfl_debug
@:fileXml('tags="haxe,release"')
@:noDebug
#end
@:access(openfl.display3D.Context3D)
@:final class BCTexture extends TextureBase
{
	@:noCompletion private static var __warned:Bool = false;
	//@:noCompletion private static var __warnedMipmap:Bool = false;
	public static inline final BC_MAGIC_NUMBER:Int = 0x20534444;
	public static final DDS_HEADER_SIZE:Int = 128;
	public static final DX10_HEADER_SIZE:Int = 148;

	public var supported:Bool = true;
	public var imageSize(default, null):Int = 0;

	private var __isSRGB:Bool = false; // sRGB colorspace (BC1/BC2/BC3/BC7)
	private var __isSigned:Bool = false; // SNORM/SF16 signed data (BC4/BC5/BC6H)
	private var __bcFormat:String = "BC7";
	private var __isDX10:Bool = true;

	private function new(context:Context3D, data:ByteArray)
	{
		super(context);

		__validateHeader(data);
		if (!supported) return;

		__detectBCFormat(data);

		// The converter marks a single channel texture in the DDS header's reserved words
		data.position = 32;
		if (__bcFormat == "BC4" && data.readUTFBytes(3) == "SWZ") __channel = data.readUnsignedByte();

		var bgfxFormat:BGFXTextureFormat = __getBGFXFormat();
		#if !emscripten
		var bgfx = __context.bgfx;
		// A format the device lacks is still usable when bgfx can decode it on upload
		// (EMULATED): the texture then costs its uncompressed size, but it draws.
		var required:Int = (__isSRGB ? bgfx.CAPS_FORMAT_TEXTURE_2D_SRGB : bgfx.CAPS_FORMAT_TEXTURE_2D) | bgfx.CAPS_FORMAT_TEXTURE_2D_EMULATED;

		if ((bgfx.getCaps().formats[bgfxFormat] & required) == 0)
		{
			__showWarning('BC compression for $__bcFormat is not available on this device.');
			supported = false;
			return;
		}
		#end

		__getImageDimensions(data);
		__computeImageSize();

		__validateImageSize(data);
		if (!supported) return;

		__format = bgfxFormat;
		__internalFormat = bgfxFormat;
		__optimizeForRenderToTexture = false;
		__streamingLevels = 0;

		__uploadBCTextureFromByteArray(data);
	}

	@:noCompletion private static function __showWarning(message:String):Void
	{
		if (__warned) return;
		__warned = true;

		#if USING_SHADOW_ENGINE
		backend.CoolUtil.showPopUp(message, "Rendering Error!");
		#else
		lime.app.Application.current.window.alert(message, "Rendering Error!");
		#end
	}

	@:noCompletion private function __getBGFXFormat():BGFXTextureFormat
	{
		return switch (__bcFormat)
		{
			case "BC1": BGFXTextureFormat.BC1;
			case "BC2": BGFXTextureFormat.BC2;
			case "BC3": BGFXTextureFormat.BC3;
			case "BC4": __isSigned ? BGFXTextureFormat.BC4S : BGFXTextureFormat.BC4;
			case "BC5": __isSigned ? BGFXTextureFormat.BC5S : BGFXTextureFormat.BC5;
			case "BC6H": __isSigned ? BGFXTextureFormat.BC6H : BGFXTextureFormat.BC6HU;
			default: BGFXTextureFormat.BC7;
		}
	}

	private function __uploadBCTextureFromByteArray(data:ByteArray):Void
	{
		var dataOffset = __isDX10 ? DX10_HEADER_SIZE : DDS_HEADER_SIZE;
		#if emscripten
		supported = __uploadWebCompressedTexture(data, dataOffset, imageSize, __getBGFXFormat(), __isSRGB, 4, 4, false);
		if (!supported) __showWarning('Could not upload $__bcFormat texture.');
		#else
		var bytes:Bytes = cast data;
		var textureBytes = new UInt8Array(bytes, dataOffset, imageSize);

		var bgfx = __context.bgfx;

		if (__textureID != null)
		{
			bgfx.destroyTexture(__textureID);
			__textureID = null;
		}

		__textureFlags = __isSRGB ? bgfx.TEXTURE_SRGB : Int64.make(0, 0);
		__textureID = bgfx.createTexture2D(__width, __height, false, 1, __internalFormat, __textureFlags, bgfx.copy(textureBytes));
		#end
	}

	// the block data is handed to `compressedTexImage2D` as a view straight into `bytes`, so the
	// container has to be checked before that view is built rather than after the driver chokes.
	@:noCompletion private override function __decodeToImage(data:ByteArray):lime.graphics.Image
	{
		if (!supported || data == null || data.length < DDS_HEADER_SIZE) return null;

		data.position = 0;
		if (data.readUnsignedInt() != BC_MAGIC_NUMBER) return null;

		return __decodeBlocksToImage(data, __isDX10 ? DX10_HEADER_SIZE : DDS_HEADER_SIZE, imageSize, __getBGFXFormat());
	}

	private function __validateHeader(bytes:ByteArray):Void
	{
		if (bytes.length < DDS_HEADER_SIZE)
		{
			trace('[ERROR] Invalid DDS file: ${bytes.length} bytes is shorter than the $DDS_HEADER_SIZE byte header!');
			supported = false;
			return;
		}

		bytes.position = 0;

		if (bytes.readUnsignedInt() != BC_MAGIC_NUMBER)
		{
			trace('[ERROR] Invalid DDS file: magic number mismatch!');
			supported = false;
			return;
		}

		var headerSize = bytes.readUnsignedInt();

		if (headerSize != 124)
		{
			trace('[ERROR] Invalid DDS file: header size is $headerSize, expected 124!');
			supported = false;
		}
	}

	private function __validateImageSize(bytes:ByteArray):Void
	{
		var dataOffset = __isDX10 ? DX10_HEADER_SIZE : DDS_HEADER_SIZE;

		if (dataOffset + imageSize > bytes.length)
		{
			trace('[ERROR] Invalid DDS file: $__bcFormat needs $imageSize bytes of blocks at offset $dataOffset, but the file is only ${bytes.length} bytes!');
			supported = false;
		}
	}

	private function __getImageDimensions(bytes:ByteArray):Void
	{
		bytes.position = 12;
		__height = bytes.readUnsignedInt();

		bytes.position = 16;
		__width = bytes.readUnsignedInt();

		#if !emscripten
		// Direct3D 11 only creates BC textures whose size is a multiple of 4
		if (__context.bgfx.getRendererType() == BGFXRendererType.DIRECT3D11)
		{
			__width = (__width + 3) & ~3;
			__height = (__height + 3) & ~3;
		}
		#end
	}

	private function __computeImageSize():Void
	{
		var blockWidth = Math.ceil(__width / 4);
		var blockHeight = Math.ceil(__height / 4);
		var blockSize = switch (__bcFormat)
		{
			case "BC1": 8;
			case "BC2", "BC3", "BC6H", "BC7": 16;
			case "BC4": 8;
			case "BC5": 16;
			default: 16;
		}

		imageSize = blockWidth * blockHeight * blockSize;
	}

	private function __detectBCFormat(bytes:ByteArray):Void
	{
		bytes.position = 84;
		var fourCC = bytes.readUTFBytes(4);

		if (fourCC == "DX10")
		{
			__isDX10 = true;
			// DXGI format stored at offset 128 (after DDS header).
			bytes.position = 128;
			var dxgiFormat = bytes.readUnsignedInt();

			switch (dxgiFormat)
			{
				case 70, 71: // BC1_TYPELESS, BC1_UNORM
					__bcFormat = "BC1";
					__isSRGB = false;
				case 72: // BC1_UNORM_SRGB
					__bcFormat = "BC1";
					__isSRGB = true;
				case 73, 74: // BC2_TYPELESS, BC2_UNORM
					__bcFormat = "BC2";
					__isSRGB = false;
				case 75: // BC2_UNORM_SRGB
					__bcFormat = "BC2";
					__isSRGB = true;
				case 76, 77: // BC3_TYPELESS, BC3_UNORM
					__bcFormat = "BC3";
					__isSRGB = false;
				case 78: // BC3_UNORM_SRGB
					__bcFormat = "BC3";
					__isSRGB = true;
				case 79, 80: // BC4_TYPELESS, BC4_UNORM
					__bcFormat = "BC4";
					__isSigned = false;
				case 81: // BC4_SNORM
					__bcFormat = "BC4";
					__isSigned = true;
				case 82, 83: // BC5_TYPELESS, BC5_UNORM
					__bcFormat = "BC5";
					__isSigned = false;
				case 84: // BC5_SNORM
					__bcFormat = "BC5";
					__isSigned = true;
				case 94, 95: // BC6H_TYPELESS, BC6H_UF16 (unsigned float)
					__bcFormat = "BC6H";
					__isSigned = false;
				case 96: // BC6H_SF16 (signed float)
					__bcFormat = "BC6H";
					__isSigned = true;
				case 97, 98: // BC7_TYPELESS, BC7_UNORM
					__bcFormat = "BC7";
					__isSRGB = false;
				case 99: // BC7_UNORM_SRGB
					__bcFormat = "BC7";
					__isSRGB = true;
				default:
					__bcFormat = "BC7";
			}
		}
		else
		{
			__isDX10 = false;
			// legacy DDS fourCC. DXT2/DXT4 are premultiplied-alpha variants that share the
			// exact block layout of DXT3/DXT5 (BC2/BC3); GL has no separate premultiplied
			// format, so they decode through the same internal format.
			switch (fourCC)
			{
				case "DXT1":
					__bcFormat = "BC1";
					__isSRGB = false;
				case "DXT2", "DXT3":
					__bcFormat = "BC2";
					__isSRGB = false;
				case "DXT4", "DXT5":
					__bcFormat = "BC3";
					__isSRGB = false;
				case "BC4U", "ATI1":
					__bcFormat = "BC4";
					__isSigned = false; // UNORM
				case "BC4S":
					__bcFormat = "BC4";
					__isSigned = true; // SNORM (signed)
				case "BC5U", "ATI2":
					__bcFormat = "BC5";
					__isSigned = false; // UNORM
				case "BC5S":
					__bcFormat = "BC5";
					__isSigned = true; // SNORM (signed)
				default:
					__bcFormat = "BC7"; // assuming DX10 if not legacy
			}
		}
	}

	public static function isBytesBC(bytes:ByteArray)
	{
		bytes.position = 0;
		var magic = bytes.readUnsignedInt();

		return magic == BC_MAGIC_NUMBER;
	}

	@:noCompletion private override function __getFramebuffer(enableDepthAndStencil:Bool, antiAlias:Int, surfaceSelector:Int):Dynamic
	{
		return null;
	}

	@:noCompletion private override function __uploadFromImage(image:lime.graphics.Image):Void
	{
		return;
	}

	@:noCompletion private override function __setSamplerState(state:SamplerState):Bool
	{
		var effectiveState = state;

		if (state.mipfilter != MIPNONE)
		{
			effectiveState = state.clone();
			effectiveState.mipfilter = MIPNONE;

			/*if (!__warnedMipmap)
			{
				trace("[WARNING] Mip filtering is not supported for BCTexture (no mip chain is uploaded); ignoring mipfilter.");
				__warnedMipmap = true;
			}*/
		}

		if (super.__setSamplerState(effectiveState))
		{
			var bgfx = __context.bgfx;
			// bgfx has no per-texture anisotropic filtering
			// it's defined globally by the reset flags
			switch (state.filter)
			{
				case ANISOTROPIC2X, ANISOTROPIC4X, ANISOTROPIC8X, ANISOTROPIC16X:
					__samplerStateFlags |= bgfx.SAMPLER_MAG_ANISOTROPIC;
					__samplerStateFlags |= bgfx.SAMPLER_MIN_ANISOTROPIC;
				default: // nothing
			}

			return true;
		}

		return false;
	}
}

#end
