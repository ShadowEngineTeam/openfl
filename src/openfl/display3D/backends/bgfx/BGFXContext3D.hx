package openfl.display3D.backends.bgfx;

import haxe.Int64;
import lime.graphics.BGFXRenderContext;
import lime.graphics.Image;
import lime.graphics.ImageBuffer;
import lime.graphics.RenderContext;
import lime.graphics.bgfx.BGFX;
import lime.graphics.bgfx.BGFXAttrib;
import lime.graphics.bgfx.BGFXAttribType;
import lime.graphics.bgfx.BGFXFrameBuffer;
import lime.graphics.bgfx.BGFXProgram;
import lime.graphics.bgfx.BGFXTexture;
import lime.graphics.bgfx.BGFXVertexLayout;
import lime.graphics.bgfx.BGFXRendererType;
import lime.graphics.bgfx.BGFXTextureFormat;
import lime.graphics.bgfx.BGFXVertexBuffer;
import lime.graphics.bgfx.BGFXViewMode;
import lime.math.Rectangle as LimeRectangle;
import lime.math.Vector2;
import openfl.display.BitmapData;
import openfl.display.Stage3D;
import openfl.display.Stage;
import openfl.display._internal.SamplerState;
import openfl.display3D.Context3D;
import openfl.display3D.Program3D.BGFXUniformCache;
import openfl.display3D._internal.Context3DState;
import openfl.display3D.textures.ASTCTexture;
import openfl.display3D.textures.BCTexture;
import openfl.display3D.textures.CubeTexture;
import openfl.display3D.textures.MultiBufferTexture;
import openfl.display3D.textures.RectangleTexture;
import openfl.display3D.textures.Texture;
import openfl.display3D.textures.TextureBase;
import openfl.errors.Error;
import openfl.errors.IllegalOperationError;
import openfl.events.EventDispatcher;
import openfl.geom.Matrix;
import openfl.geom.Matrix3D;
import openfl.geom.Point;
import openfl.geom.Rectangle;
import openfl.utils.AGALMiniAssembler;
import openfl.utils.ByteArray;
import openfl.utils._internal.Float32Array;
import openfl.utils._internal.UInt16Array;
import openfl.utils._internal.UInt8Array;

@:access(openfl.display3D._internal.Context3DState)
@:access(openfl.display3D.textures.ASTCTexture)
@:access(openfl.display3D.textures.CubeTexture)
@:access(openfl.display3D.textures.MultiBufferTexture)
@:access(openfl.display3D.textures.BCTexture)
@:access(openfl.display3D.textures.RectangleTexture)
@:access(openfl.display3D.textures.TextureBase)
@:access(openfl.display3D.textures.Texture)
@:access(openfl.display3D.IndexBuffer3D)
@:access(openfl.display3D.Program3D)
@:access(openfl.display3D.VertexBuffer3D)
@:access(openfl.display.BitmapData)
@:access(openfl.display.Bitmap)
@:access(openfl.display.DisplayObjectRenderer)
@:access(openfl.display.Shader)
@:access(openfl.display.ShaderParameter)
@:access(openfl.display.Stage)
@:access(openfl.display.Stage3D)
@:access(openfl.geom.Point)
@:access(openfl.geom.Rectangle)
class BGFXContext3D implements openfl.display3D.IContext3D
{
	@:noCompletion private var parent:Context3D;

	public static var supportsVideoTexture(default, null):Bool = false;

	public var totalGPUMemory(get, never):Float;

	@:noCompletion private static var __maxViews:Int = -1;
	@:noCompletion private static var __driverInfo:String;
	@:noCompletion private static var __depthStencil:Int = -1;
	@:noCompletion private static var __maxViewportDims:Int = -1;
	@:noCompletion private static var __memoryCurrentAvailable:Float = -1;
	@:noCompletion private static var __memoryTotalAvailable:Float = -1;
	@:noCompletion private static var __supportedDepth:Null<BGFXTextureFormat>;

	@:noCompletion public var bgfx:BGFXRenderContext;

	@:noCompletion private var __maxTextureMaxAnisotropy:Float = 0;
	@:noCompletion private var __textureMaxAnisotropy:Int = 0;
	@:noCompletion private var __vertexStreams:Array<VertexBuffer3D> = [];
	@:noCompletion private var __currentViewId:Int;
	@:noCompletion private var __viewBusy:Bool = false;
	@:noCompletion private var __drawClearing:Bool = false;
	@:noCompletion private var __nextViewId:Int = 1;
	@:noCompletion private var __backBufferAntiAlias:Int;
	@:noCompletion private var __backBufferTexture:RectangleTexture;
	@:noCompletion private var __backBufferWantsBestResolutionOnBrowserZoom:Bool;
	@:noCompletion private var __renderStage3DProgram:Program3D;
	@:noCompletion private var __frontBufferTexture:RectangleTexture;
	@:noCompletion private var __positionScale:Float32Array;
	@:noCompletion private var __quadIndexBufferCount:Int;
	@:noCompletion private var __stage3D:Stage3D;
	@:noCompletion private var __presentProgram:Program3D;
	@:noCompletion private var __presentVertexBuffer:VertexBuffer3D;
	@:noCompletion private var __presentIndexBuffer:IndexBuffer3D;
	@:noCompletion private var __presenting:Bool = false;
	@:noCompletion private var __savedDrawState:Context3DState = new Context3DState();
	@:noCompletion private var __savedDrawSamplers:Array<SamplerState> = [];
	@:noCompletion private var __flushingFrame:Bool = false;
	@:noCompletion private var __awaitForPresent:Bool = false;
	@:noCompletion private var __copyProgram:Program3D;
	@:noCompletion private var __fillProgram:Program3D;
	@:noCompletion private var __fillLayout:BGFXVertexLayout;
	@:noCompletion private var __copyVertexBuffer:BGFXVertexBuffer;
	@:noCompletion private var __copyScale:Float32Array = new Float32Array(4);

	@:noCompletion private var __drawViewRect:Rectangle = new Rectangle();
	@:noCompletion private var __drawScissorRect:Rectangle = new Rectangle();
	@:noCompletion private var __drawScissorEnabled:Bool = false;

	@:noCompletion private var __scaledBackBufferWidth(get, never):Int;
	@:noCompletion private var __scaledBackBufferHeight(get, never):Int;

	@:noCompletion public var __totalPendingDestroySize:Int = 0;

	// Around almost 128MB is the queue limit
	@:noCompletion private static inline var MAX_TOTAL_PENDING_DESTROY_SIZE:Int = 128 * 1024 * 1024;

	// Def gotta move these to a shader class but so lazy to do dat
	@:noCompletion private static inline var PRESENT_VERTEX_SOURCE:String = "
		attribute vec4 openfl_Position;
		attribute vec2 openfl_TextureCoord;

		varying vec2 openfl_TextureCoordv;

		void main(void)
		{
			openfl_TextureCoordv = openfl_TextureCoord;
			gl_Position = vec4(openfl_Position.xy, 0.0, 1.0);
		}
	";

	@:noCompletion private static inline var COPY_VERTEX_SOURCE:String = "
		attribute vec4 openfl_Position;
		attribute vec2 openfl_TextureCoord;

		varying vec2 openfl_TextureCoordv;

		uniform vec4 openfl_CopyScale;

		void main(void)
		{
			openfl_TextureCoordv = openfl_TextureCoord * openfl_CopyScale.xy;
			gl_Position = vec4(openfl_Position.xy, 0.0, 1.0);
		}
	";

	@:noCompletion private static inline var FILL_VERTEX_SOURCE:String = "
		attribute vec4 openfl_Position;
		attribute vec4 openfl_TextureCoord;

		varying vec4 openfl_FillColor;

		void main(void)
		{
			openfl_FillColor = openfl_TextureCoord;
			gl_Position = vec4(openfl_Position.xy, 0.0, 1.0);
		}
	";

	@:noCompletion private static inline var FILL_FRAGMENT_SOURCE:String = "
		varying vec4 openfl_FillColor;

		void main(void)
		{
			gl_FragColor = openfl_FillColor;
		}
	";

	@:noCompletion private static inline var PRESENT_FRAGMENT_SOURCE:String = "
		varying vec2 openfl_TextureCoordv;

		uniform sampler2D openfl_Texture;

		void main(void)
		{
			gl_FragColor = texture2D(openfl_Texture, openfl_TextureCoordv);
		}
	";

	@:noCompletion private function new(parent:Context3D, stage:Stage, contextState:Context3DState = null, stage3D:Stage3D = null)
	{
		this.parent = parent;
		parent.__backend = this;

		parent.__stage = stage;
		__stage3D = stage3D;
		parent.__context = stage.window.context;
		parent.__contextState = (contextState != null) ? contextState : new Context3DState();
		parent.__state = new Context3DState();

		parent.driverInfo = "BGFX (Direct blitting)";
		parent.profile = STANDARD;

		bgfx = parent.__context.bgfx;
		parent.__bgfx = bgfx;

		parent.__vertexConstants = new Float32Array(4 * 128);
		parent.__fragmentConstants = new Float32Array(4 * 128);
		__positionScale = new Float32Array([1.0, 1.0, 1.0, 1.0]);
		parent.__programs = new Map<String, Program3D>();

		if (__maxViewportDims == -1)
		{
			// dunno if this is correct...
			// __maxViewportDims = bgfx.getCaps().limits.maxTextureSize;
			__maxViewportDims = 16384;
		}

		parent.maxBackBufferWidth = __maxViewportDims;
		parent.maxBackBufferHeight = __maxViewportDims;

		if (__memoryTotalAvailable == -1)
		{
			var stats = bgfx.getStats();
			__memoryTotalAvailable = stats.gpuMemoryMax;
			__memoryCurrentAvailable = stats.gpuMemoryMax - stats.gpuMemoryUsed;
		}

		if (__driverInfo == null)
		{
			// PCI vendor IDs, the mobile and virtual ones come from Vulkan and WebGPU
			var vendors = [
				0x0001 => "Software",
				0x0005 => "Mesa",
				0x1002 => "Advanced Micro Devices, Inc.",
				0x1010 => "Imagination Technologies",
				0x106b => "Apple",
				0x10de => "NVIDIA",
				0x13b5 => "ARM",
				0x1414 => "Microsoft",
				0x144d => "Samsung",
				0x14e4 => "Broadcom",
				0x15ad => "VMware",
				0x19e5 => "Huawei",
				0x1ae0 => "Google",
				0x1af4 => "Red Hat (virtio)",
				0x1d17 => "Zhaoxin",
				0x1ed5 => "Moore Threads",
				0x5143 => "Qualcomm",
				0x8086 => "Intel"
			];
			var caps = bgfx.getCaps();
			var renderer = bgfx.getRendererName(caps.rendererType);

			// Some browsers (Firefox) hide the WebGPU adapter details, which leaves the device name empty and the vendor ID at 0
			var device = bgfx.getDeviceName();
			var hasDevice = (device != null && device != "");
			var hasVendor = (caps.vendorId != 0);

			var unknown = #if emscripten "hidden by browser" #else "unknown" #end;
			var vendor = unknown;

			if (hasVendor)
			{
				vendor = vendors.exists(caps.vendorId) ? vendors[caps.vendorId] : "0x" + StringTools.hex(caps.vendorId, 4);
			}

			if (!hasDevice) device = unknown;

			__driverInfo = "BGFX Renderer Vendor=" + vendor + " Device=" + device + " Backend Renderer=" + renderer;
		}

		__maxViews = bgfx.getCaps().limits.maxViews;

		parent.driverInfo = __driverInfo;

		VertexBuffer3D.__registerDefaultLayouts(parent);
		parent.__quadIndexBufferElements = Math.floor(0xFFFF / 4);
		__quadIndexBufferCount = parent.__quadIndexBufferElements * 6;

		var data = new UInt16Array(__quadIndexBufferCount);

		var index:UInt = 0;
		var vertex:UInt = 0;

		for (i in 0...parent.__quadIndexBufferElements)
		{
			data[index] = vertex;
			data[index + 1] = vertex + 1;
			data[index + 2] = vertex + 2;
			data[index + 3] = vertex + 2;
			data[index + 4] = vertex + 1;
			data[index + 5] = vertex + 3;

			index += 6;
			vertex += 4;
		}

		parent.__quadIndexBuffer = createIndexBuffer(__quadIndexBufferCount);
		parent.__quadIndexBuffer.uploadFromTypedArray(data);

		__setViewId(0);
	}

	public function clear(red:Float = 0, green:Float = 0, blue:Float = 0, alpha:Float = 1, depth:Float = 1, stencil:UInt = 0,
			mask:UInt = Context3DClearMask.ALL):Void
	{
		__clear(false, red, green, blue, alpha, depth, stencil, mask);
	}

	@:noCompletion private function __clear(useScissor:Bool, red:Float = 0, green:Float = 0, blue:Float = 0, alpha:Float = 1, depth:Float = 1,
			stencil:UInt = 0, mask:UInt = Context3DClearMask.ALL)
	{
		var flags = 0;
		if (mask & Context3DClearMask.COLOR != 0) flags |= bgfx.CLEAR_COLOR;
		if (mask & Context3DClearMask.DEPTH != 0) flags |= bgfx.CLEAR_DEPTH;
		if (mask & Context3DClearMask.STENCIL != 0) flags |= bgfx.CLEAR_STENCIL;

		if (mask & Context3DClearMask.COLOR != 0 && parent.__state.renderToTexture == null)
		{
			if (parent.__stage.context3D == parent && parent.__stage.__renderer != null && !parent.__stage.__renderer.__cleared)
				parent.__stage.__renderer.__cleared = true;
			parent.__cleared = true;
			parent.__backBufferDirty = true;
		}

		if (flags == 0) return;

		__refreshView();
		__flushViewport();

		if (useScissor)
		{
			__flushScissor();
			if (__drawScissorEnabled)
			{
				final rect = __drawViewRect.intersection(__drawScissorRect);
				__setDrawViewRect(Std.int(rect.x), Std.int(rect.y), Std.int(rect.width), Std.int(rect.height));
			}
		}

		if (__drawViewRect.isEmpty()) return;

		final rgba = (Std.int(red * 255) << 24) | (Std.int(green * 255) << 16) | (Std.int(blue * 255) << 8) | Std.int(alpha * 255);

		bgfx.setViewClear(__currentViewId, flags, rgba, depth, stencil);
		__viewBusy = true;

		if (__drawClearing) return;

		// Make sure the view is always cleared even if we did not submit new data
		bgfx.touch(__currentViewId);
		BGFXUniformCache.reset();
		setTextures.resize(0);
	}

	@:noCompletion private function __setViewId(id:Int = 0)
	{
		__currentViewId = id;
		__viewBusy = false;
		__drawViewRect.setTo(0, 0, -1, -1);
		bgfx.setViewMode(id, BGFXViewMode.SEQUENTIAL);
	}

	@:noCompletion private function __refreshView():Void
	{
		if (!__viewBusy) return;

		final target = parent.__state.renderToTexture;
		final framebuffer = target != null ? target.__getFramebuffer(parent.__state.renderToTextureDepthStencil, parent.__state.renderToTextureAntiAlias,
			parent.__state.renderToTextureSurfaceSelector) : parent.__state.__primaryBGFXFramebuffer;

		__setViewId(__getFreeViewID());
		bgfx.setViewFrameBuffer(__currentViewId, framebuffer);

		bgfx.setViewClear(__currentViewId, 0, 0, 1.0, 0);
	}

	@:noCompletion private function __getFreeViewID():Int
	{
		// Workaround for if we ran out of views.
		// Store the current frame's work in our back buffer texture, not the screen.
		// The views are now reset so we continue the other half and slap it ontop of out backbuffer texture then onto screen.
		if ((__nextViewId >= __maxViews - 1 || __totalPendingDestroySize >= MAX_TOTAL_PENDING_DESTROY_SIZE)
			&& !__flushingFrame) __flushFrame();

		return __nextViewId++;
	}

	@:noCompletion private function __flushFrame():Int
	{
		__flushingFrame = true;
		final frame = __endFrame(bgfx.FRAME_FLUSH);
		__flushingFrame = false;

		__submitProgramUniforms();
		return frame;
	}

	@:noCompletion private function __submitProgramUniforms():Void
	{
		var program = parent.__state.program;
		if (program == null || program.__bgfxUniforms == null) return;

		for (uniform in program.__bgfxUniforms)
			uniform.submit(bgfx);
	}

	@:noCompletion private function __endFrame(flags:Int):Int
	{
		final frame = bgfx.frame(flags);
		bgfx.discard(bgfx.DISCARD_BINDINGS);
		__totalPendingDestroySize = 0;

		BGFXUniformCache.reset();
		setTextures.resize(0);
		parent.__frameId++;

		if (parent.__buffersReset.length > 0)
		{
			for (reset in parent.__buffersReset)
				reset();
			parent.__buffersReset = [];
		}

		__nextViewId = 1;
		return frame;
	}

	public function configureBackBuffer(width:Int, height:Int, antiAlias:Int, enableDepthAndStencil:Bool = true, wantsBestResolution:Bool = false,
			wantsBestResolutionOnBrowserZoom:Bool = false):Void
	{
		__backBufferAntiAlias = antiAlias;
		parent.__state.backBufferEnableDepthAndStencil = enableDepthAndStencil;
		parent.__backBufferWantsBestResolution = wantsBestResolution;
		__backBufferWantsBestResolutionOnBrowserZoom = wantsBestResolutionOnBrowserZoom;

		if (__stage3D == null)
		{
			parent.backBufferWidth = width;
			parent.backBufferHeight = height;

			__updateBackBufferView();
		}
		else
		{
			if (__backBufferTexture == null || parent.backBufferWidth != width || parent.backBufferHeight != height)
			{
				if (__backBufferTexture != null) __backBufferTexture.dispose();
				if (__frontBufferTexture != null) __frontBufferTexture.dispose();

				__backBufferTexture = new RectangleTexture(parent, width, height, Context3DTextureFormat.RGBA, true, true);
				__frontBufferTexture = new RectangleTexture(parent, width, height, Context3DTextureFormat.RGBA, true, true);

				if (__stage3D.__vertexBuffer == null)
				{
					__stage3D.__vertexBuffer = createVertexBuffer(4, 5);
				}

				var scaledWidth = width;
				var scaledHeight = height;
				var vertexData:Array<Float> = [
					scaledWidth,
					scaledHeight,
					0.0,
					1.0,
					1.0,
					0.0,
					scaledHeight,
					0.0,
					0.0,
					1.0,
					scaledWidth,
					0.0,
					0.0,
					1.0,
					0.0,
					0.0,
					0.0,
					0.0,
					0.0,
					0.0
				];

				__stage3D.__vertexBuffer.uploadFromArray(vertexData, 0, 20);

				if (__stage3D.__indexBuffer == null)
				{
					__stage3D.__indexBuffer = createIndexBuffer(6);

					var indexData:Array<UInt> = [0, 1, 2, 2, 1, 3];

					__stage3D.__indexBuffer.uploadFromArray(indexData, 0, 6);
				}
			}

			parent.backBufferWidth = width;
			parent.backBufferHeight = height;

			__backBufferAntiAlias = antiAlias;
			parent.__state.backBufferEnableDepthAndStencil = enableDepthAndStencil;
			parent.__backBufferWantsBestResolution = wantsBestResolution;
			__backBufferWantsBestResolutionOnBrowserZoom = wantsBestResolutionOnBrowserZoom;
			parent.__state.__primaryBGFXFramebuffer = __backBufferTexture.__getFramebuffer(enableDepthAndStencil, antiAlias, 0);
			__frontBufferTexture.__getFramebuffer(enableDepthAndStencil, antiAlias, 0);

			bgfx.setViewFrameBuffer(__currentViewId, parent.__state.__primaryBGFXFramebuffer);
			bgfx.setViewRect(__currentViewId, 0, 0, width, height);
			__drawViewRect.setTo(0, 0, width, height);
		}
	}

	@:noCompletion private var __bgfxDepthFormat(get, never):Int;

	@:noCompletion private inline function get___bgfxDepthFormat():Int
		return __getSupportedDepth();

	@:noCompletion private static function __getSupportedDepth():BGFXTextureFormat
	{
		if (__supportedDepth != null) return __supportedDepth;

		var formats = [D24S8, D32F, D24, D16];
		for (format in formats)
			if (BGFX.isTextureValid(0, false, 1, format, BGFX.TEXTURE_RT_WRITE_ONLY)) return __supportedDepth = format;

		return D24S8;
	}

	public function createCubeTexture(size:Int, format:Context3DTextureFormat, optimizeForRenderToTexture:Bool, streamingLevels:Int = 0):CubeTexture
	{
		return new CubeTexture(parent, size, format, optimizeForRenderToTexture, streamingLevels);
	}

	public function createIndexBuffer(numIndices:Int, bufferUsage:Context3DBufferUsage = STATIC_DRAW):IndexBuffer3D
	{
		return new IndexBuffer3D(parent, numIndices, bufferUsage);
	}

	public function createProgram(format:Context3DProgramFormat = AGAL):Program3D
	{
		return new Program3D(parent, format);
	}

	public function createRectangleTexture(width:Int, height:Int, format:Context3DTextureFormat, optimizeForRenderToTexture:Bool):RectangleTexture
	{
		return new RectangleTexture(parent, width, height, format, optimizeForRenderToTexture);
	}

	public function createTexture(width:Int, height:Int, format:Context3DTextureFormat, optimizeForRenderToTexture:Bool, streamingLevels:Int = 0):Texture
	{
		return new Texture(parent, width, height, format, optimizeForRenderToTexture, streamingLevels);
	}

	public function isASTCSupported():Bool
	{
		if (ASTCTexture.__astcCompressedTexturesSupported == null)
		{
			// Use 4x4 as an example since there's no general ASTC format
			var astcFormat = bgfx.getCaps().formats[ASTC4x4];

			// There's also CAPS_FORMAT_TEXTURE_2D_EMULATED but i don't know if it would still retain the benifits of ASTC
			ASTCTexture.__astcCompressedTexturesSupported = (astcFormat & bgfx.CAPS_FORMAT_TEXTURE_2D) != 0;
		}

		return ASTCTexture.__astcCompressedTexturesSupported == true;
	}

	public function createASTCTexture(data:ByteArray, isSRGB:Bool = false, isHDR:Bool = false):ASTCTexture
	{
		return new ASTCTexture(parent, data, isSRGB, isHDR);
	}

	public function createBCTexture(data:ByteArray):BCTexture
	{
		return new BCTexture(parent, data);
	}

	public function createMultiBufferTexture(width:Int, height:Int, formats:Array<Context3DTextureFormat>):MultiBufferTexture
	{
		return new MultiBufferTexture(parent, width, height, formats);
	}

	public function createVertexBuffer(numVertices:Int, data32PerVertex:Int, bufferUsage:Context3DBufferUsage = STATIC_DRAW):VertexBuffer3D
	{
		return new VertexBuffer3D(parent, numVertices, data32PerVertex, bufferUsage);
	}

	public function dispose(recreate:Bool = true):Void
	{
		// TODO: Dispose all related buffers

		bgfx = null;
		parent.__bgfx = null;
		__dispose();
	}

	public function drawToBitmapData(destination:BitmapData, srcRect:Rectangle = null, destPoint:Point = null):Void
	{
		if (destination == null || __backBufferTexture == null) return;

		final width = __scaledBackBufferWidth;
		final height = __scaledBackBufferHeight;
		final rect = srcRect != null ? srcRect : new Rectangle(0, 0, width, height);
		final x = destPoint != null ? destPoint.x : 0;
		final y = destPoint != null ? destPoint.y : 0;

		// The back buffer is the way up the screen is, a bitmap is the other way where the origin is at the bottom left
		final matrix = bgfx.getCaps().originBottomLeft ? new Matrix(1, 0, 0, -1, x - rect.x, y - rect.y + height) : new Matrix(1, 0, 0, 1, x - rect.x, y - rect.y);
		destination.draw(BitmapData.fromTexture(__backBufferTexture), matrix, null, null, new Rectangle(x, y, rect.width, rect.height));
	}

	public function drawTriangles(indexBuffer:IndexBuffer3D, firstIndex:Int = 0, numTriangles:Int = -1):Void
	{
		if (parent.__state.program == null || parent.__state.program.__shaderProgram == null || __vertexStreams.length == 0) return;

		if (parent.__state.renderToTexture == null && !__presenting)
		{
			__drawClearing = true;
			if (parent.__stage.context3D == parent && parent.__stage.__renderer != null && !parent.__stage.__renderer.__cleared)
				parent.__stage.__renderer.__clear();
			if (!parent.__cleared) clear(0, 0, 0, 0, 1, 0, Context3DClearMask.COLOR);
			__drawClearing = false;
		}

		var count = (numTriangles == -1) ? indexBuffer.__numIndices : (numTriangles * 3);

		__flush();

		__bindVertexStreams(-1);

		indexBuffer.__prepareForDraw();

		switch (indexBuffer.__idbh)
		{
			case Static(ib):
				bgfx.setIndexBufferIndices(ib, firstIndex, count);
			case Dynamic(ib):
				bgfx.setDynamicIndexBufferIndices(ib, firstIndex, count);
			case Transient(ib, _):
				bgfx.setTransientIndexBufferIndices(ib, firstIndex, count);
		}

		bgfx.setState(__buildState(), 0);

		if (parent.__state.renderToTexture == null) parent.__backBufferDirty = true;

		bgfx.submit(__currentViewId, parent.__state.program.__shaderProgram, 0, bgfx.DISCARD_STATE | bgfx.DISCARD_INDEX_BUFFER | bgfx.DISCARD_VERTEX_STREAMS);

		if (count <= 0 || indexBuffer.__numIndices <= 0 || __isDrawInvalid()) BGFXUniformCache.reset();
		__viewBusy = true;
		__vertexStreams.resize(0);
	}

	@:noCompletion private inline function __bindVertexStreams(vertices:Int):Void
	{
		for (i in 0...__vertexStreams.length)
		{
			__vertexStreams[i].__buildLayoutQueue();
			__vertexStreams[i].__updateLayout(vertices, i);
		}
	}

	private function __buildState():Int64
	{
		var state:Int64 = Int64.make(0, 0);

		if (parent.__state.colorMaskRed) state |= bgfx.STATE_WRITE_R;
		if (parent.__state.colorMaskGreen) state |= bgfx.STATE_WRITE_G;
		if (parent.__state.colorMaskBlue) state |= bgfx.STATE_WRITE_B;
		if (parent.__state.colorMaskAlpha) state |= bgfx.STATE_WRITE_A;

		if (parent.__state.backBufferEnableDepthAndStencil)
		{
			if (parent.__state.depthMask) state |= bgfx.STATE_WRITE_Z;

			switch (parent.__state.depthCompareMode)
			{
				case ALWAYS:
					state |= bgfx.STATE_DEPTH_TEST_ALWAYS;
				case EQUAL:
					state |= bgfx.STATE_DEPTH_TEST_EQUAL;
				case GREATER:
					state |= bgfx.STATE_DEPTH_TEST_GREATER;
				case GREATER_EQUAL:
					state |= bgfx.STATE_DEPTH_TEST_GEQUAL;
				case LESS:
					state |= bgfx.STATE_DEPTH_TEST_LESS;
				case LESS_EQUAL:
					state |= bgfx.STATE_DEPTH_TEST_LEQUAL;
				case NEVER:
					state |= bgfx.STATE_DEPTH_TEST_NEVER;
				case NOT_EQUAL:
					state |= bgfx.STATE_DEPTH_TEST_NOTEQUAL;
			}
		}

		if (parent.__state.culling != NONE)
		{
			var flipped = parent.__state.renderToTexture == null;
			switch (parent.__state.culling)
			{
				case BACK:
					state |= flipped ? bgfx.STATE_CULL_CCW : bgfx.STATE_CULL_CW;
				case FRONT:
					state |= flipped ? bgfx.STATE_CULL_CW : bgfx.STATE_CULL_CCW;
				case FRONT_AND_BACK, NONE:
					state |= 0; // :(
			}
		}

		inline function contextBlendToBGFX(blend:Context3DBlendFactor):Int64
		{
			return switch (blend)
			{
				case DESTINATION_ALPHA:
					bgfx.STATE_BLEND_DST_ALPHA;
				case DESTINATION_COLOR:
					bgfx.STATE_BLEND_DST_COLOR;
				case ONE:
					bgfx.STATE_BLEND_ONE;
				case ONE_MINUS_DESTINATION_ALPHA:
					bgfx.STATE_BLEND_INV_DST_ALPHA;
				case ONE_MINUS_DESTINATION_COLOR:
					bgfx.STATE_BLEND_INV_DST_COLOR;
				case ONE_MINUS_SOURCE_ALPHA:
					bgfx.STATE_BLEND_INV_SRC_ALPHA;
				case ONE_MINUS_SOURCE_COLOR:
					bgfx.STATE_BLEND_INV_SRC_COLOR;
				case SOURCE_ALPHA:
					bgfx.STATE_BLEND_SRC_ALPHA;
				case SOURCE_COLOR:
					bgfx.STATE_BLEND_SRC_COLOR;
				case ZERO:
					bgfx.STATE_BLEND_ZERO;
				default: 0;
			}
		}
		state |= bgfx.blendFuncSeparate(contextBlendToBGFX(parent.__state.blendSourceRGBFactor), contextBlendToBGFX(parent.__state.blendDestinationRGBFactor),
			contextBlendToBGFX(parent.__state.blendSourceAlphaFactor), contextBlendToBGFX(parent.__state.blendDestinationAlphaFactor));

		state |= __blendEquation;

		return state;
	}

	public function present():Void
	{
		// setRenderToBackBuffer();

		if (__stage3D != null && __backBufferTexture != null)
		{
			if (!parent.__cleared)
			{
				// Make sure texture is initialized
				clear(0, 0, 0, 0, 1, 0, Context3DClearMask.COLOR);
			}

			// 	var cacheBuffer = __backBufferTexture;
			// 	__backBufferTexture = __frontBufferTexture;
			// 	__frontBufferTexture = cacheBuffer;

			// 	__state.__primaryBGFXFramebuffer = __backBufferTexture.__getFramebuffer(__state.backBufferEnableDepthAndStencil, __backBufferAntiAlias, 0);
			parent.__cleared = false;
		}

		if (parent.__state.renderToTexture == null)
		{
			__presentBackBuffer();
			__endFrame(bgfx.FRAME_NONE);

			if (__awaitForPresent)
			{
				__awaitForPresent = false;
				__endFrame(bgfx.FRAME_FLUSH);
			}

			__setViewId(0);
			bgfx.setViewClear(0, 0, 0, 1.0, 0);

			__updateBackBufferView();

			if (__stage3D == null && parent.__state.__primaryBGFXFramebuffer != null)
			{
				bgfx.setViewFrameBuffer(0, parent.__state.__primaryBGFXFramebuffer);
				bgfx.setViewRect(0, 0, 0, __scaledBackBufferWidth, __scaledBackBufferHeight);
				__drawViewRect.setTo(0, 0, __scaledBackBufferWidth, __scaledBackBufferHeight);
			}
		}

		parent.__present = true;
	}

	public function awaitForPresent():Void
	{
		__awaitForPresent = true;
	}

	public function setBlendFactors(sourceFactor:Context3DBlendFactor, destinationFactor:Context3DBlendFactor):Void
	{
		setBlendFactorsSeparate(sourceFactor, destinationFactor, sourceFactor, destinationFactor);
	}

	@:dox(hide) @:noCompletion private function setBlendFactorsSeparate(sourceRGBFactor:Context3DBlendFactor, destinationRGBFactor:Context3DBlendFactor,
			sourceAlphaFactor:Context3DBlendFactor, destinationAlphaFactor:Context3DBlendFactor):Void
	{
		parent.__state.blendSourceRGBFactor = sourceRGBFactor;
		parent.__state.blendDestinationRGBFactor = destinationRGBFactor;
		parent.__state.blendSourceAlphaFactor = sourceAlphaFactor;
		parent.__state.blendDestinationAlphaFactor = destinationAlphaFactor;

		__setGLBlendEquation(GL_FUNC_ADD);
	}

	public function setColorMask(red:Bool, green:Bool, blue:Bool, alpha:Bool):Void
	{
		parent.__state.colorMaskRed = red;
		parent.__state.colorMaskGreen = green;
		parent.__state.colorMaskBlue = blue;
		parent.__state.colorMaskAlpha = alpha;
	}

	public function setCulling(triangleFaceToCull:Context3DTriangleFace):Void
	{
		parent.__state.culling = triangleFaceToCull;
	}

	public function setDepthTest(depthMask:Bool, passCompareMode:Context3DCompareMode):Void
	{
		parent.__state.depthMask = depthMask;
		parent.__state.depthCompareMode = passCompareMode;
	}

	public function setProgram(program:Program3D):Void
	{
		if (parent.__state.program != program) setTextures.resize(0);

		parent.__state.program = program;
		parent.__state.shader = null;

		if (program != null)
		{
			for (i in 0...program.__samplerStates.length)
			{
				if (parent.__state.samplerStates[i] == null)
				{
					parent.__state.samplerStates[i] = program.__samplerStates[i].clone();
				}
				else
				{
					parent.__state.samplerStates[i].copyFrom(program.__samplerStates[i]);
				}
			}
		}
	}

	public function setProgramConstantsFromByteArray(programType:Context3DProgramType, firstRegister:Int, numRegisters:Int, data:ByteArray,
			byteArrayOffset:UInt):Void
	{
		if (numRegisters == 0 || parent.__state.program == null) return;

		// A GLSL program has uniforms instead
		if (parent.__state.program.__format == GLSL) return;

		if (numRegisters == -1)
		{
			numRegisters = ((data.length >> 2) - byteArrayOffset);
		}

		var isVertex = (programType == VERTEX);
		var dest = isVertex ? parent.__vertexConstants : parent.__fragmentConstants;

		var floatData = Float32Array.fromBytes(data, 0);
		var outOffset = firstRegister * 4;
		var inOffset = Std.int(byteArrayOffset / 4);

		for (i in 0...(numRegisters * 4))
		{
			dest[outOffset + i] = floatData[inOffset + i];
		}

		if (parent.__state.program != null)
		{
			parent.__state.program.__markDirty(isVertex, firstRegister, numRegisters);
		}
	}

	public function setProgramConstantsFromMatrix(programType:Context3DProgramType, firstRegister:Int, matrix:Matrix3D, transposedMatrix:Bool = false):Void
	{
		if (parent.__state.program != null && parent.__state.program.__format == GLSL) {}
		else
		{
			var isVertex = (programType == VERTEX);
			var dest = isVertex ? parent.__vertexConstants : parent.__fragmentConstants;
			var source = matrix.rawData;
			var i = firstRegister * 4;

			if (transposedMatrix)
			{
				dest[i++] = source[0];
				dest[i++] = source[4];
				dest[i++] = source[8];
				dest[i++] = source[12];

				dest[i++] = source[1];
				dest[i++] = source[5];
				dest[i++] = source[9];
				dest[i++] = source[13];

				dest[i++] = source[2];
				dest[i++] = source[6];
				dest[i++] = source[10];
				dest[i++] = source[14];

				dest[i++] = source[3];
				dest[i++] = source[7];
				dest[i++] = source[11];
				dest[i++] = source[15];
			}
			else
			{
				dest[i++] = source[0];
				dest[i++] = source[1];
				dest[i++] = source[2];
				dest[i++] = source[3];

				dest[i++] = source[4];
				dest[i++] = source[5];
				dest[i++] = source[6];
				dest[i++] = source[7];

				dest[i++] = source[8];
				dest[i++] = source[9];
				dest[i++] = source[10];
				dest[i++] = source[11];

				dest[i++] = source[12];
				dest[i++] = source[13];
				dest[i++] = source[14];
				dest[i++] = source[15];
			}

			if (parent.__state.program != null)
			{
				parent.__state.program.__markDirty(isVertex, firstRegister, 4);
			}
		}
	}

	public function setProgramConstantsFromVector(programType:Context3DProgramType, firstRegister:Int, data:Vector<Float>, numRegisters:Int = -1):Void
	{
		if (numRegisters == 0) return;

		if (parent.__state.program != null && parent.__state.program.__format == GLSL) {}
		else
		{
			if (numRegisters == -1)
			{
				numRegisters = (data.length >> 2);
			}

			var isVertex = (programType == VERTEX);
			var dest = isVertex ? parent.__vertexConstants : parent.__fragmentConstants;
			var source = data;

			var sourceIndex = 0;
			var destIndex = firstRegister * 4;

			for (i in 0...numRegisters)
			{
				dest[destIndex++] = source[sourceIndex++];
				dest[destIndex++] = source[sourceIndex++];
				dest[destIndex++] = source[sourceIndex++];
				dest[destIndex++] = source[sourceIndex++];
			}

			if (parent.__state.program != null)
			{
				parent.__state.program.__markDirty(isVertex, firstRegister, numRegisters);
			}
		}
	}

	public function setProgramConstantsFromArray(programType:Context3DProgramType, firstRegister:Int, data:Array<Float>, numRegisters:Int = -1):Void
	{
		if (numRegisters == 0) return;

		if (parent.__state.program != null && parent.__state.program.__format == GLSL) {}
		else
		{
			if (numRegisters == -1)
			{
				numRegisters = (data.length >> 2);
			}

			var isVertex = (programType == VERTEX);
			var dest = isVertex ? parent.__vertexConstants : parent.__fragmentConstants;
			var source = data;

			var sourceIndex = 0;
			var destIndex = firstRegister * 4;

			for (i in 0...numRegisters)
			{
				dest[destIndex++] = source[sourceIndex++];
				dest[destIndex++] = source[sourceIndex++];
				dest[destIndex++] = source[sourceIndex++];
				dest[destIndex++] = source[sourceIndex++];
			}

			if (parent.__state.program != null)
			{
				parent.__state.program.__markDirty(isVertex, firstRegister, numRegisters);
			}
		}
	}

	@:noCompletion public function __blitTexture(dst:TextureBase, src:TextureBase, width:Int, height:Int):Bool
	{
		return __drawCopy(dst, src, width, height);
	}

	/**
		Reads a texture's pixels as BGRA, once everything up to now is drawn into it.
	**/
	@:noCompletion public function __readTexture(texture:TextureBase, pixels:UInt8Array):Bool
	{
		if (texture.__textureID == null) return false;

		#if emscripten
		// The browser only hands the pixels over after this returns
		if (bgfx.getRendererType() == BGFXRendererType.WEBGPU) return false;
		#end

		final width = texture.__width;
		final height = texture.__height;
		final format = texture.__internalFormat;
		final staging = bgfx.createTexture2D(width, height, false, 1, format, bgfx.TEXTURE_BLIT_DST | bgfx.TEXTURE_READ_BACK, null);
		if (staging == null) return false;

		final view = __getFreeViewID();
		bgfx.setViewMode(view, BGFXViewMode.SEQUENTIAL);
		bgfx.blit(view, {handle: staging}, {handle: texture.__textureID, width: width, height: height});

		final ready = bgfx.readTexture({handle: staging}, pixels);
		var tries = 0;
		while (__flushFrame() < ready && tries++ < 8) {}

		bgfx.destroyTexture(staging);

		if (format == BGFXTextureFormat.RGBA8)
		{
			var i = 0;
			while (i < pixels.length)
			{
				final red = pixels[i];
				pixels[i] = pixels[i + 2];
				pixels[i + 2] = red;
				i += 4;
			}
		}

		__viewBusy = true;
		__refreshView();
		return tries < 8;
	}

	@:noCompletion public function __clearRenderTarget(framebuffer:BGFXFrameBuffer, width:Int, height:Int):Void
	{
		var clearView = __getFreeViewID();
		bgfx.setViewMode(clearView, BGFXViewMode.SEQUENTIAL);
		bgfx.setViewFrameBuffer(clearView, framebuffer);
		bgfx.setViewRect(clearView, 0, 0, width, height);
		bgfx.setViewClear(clearView, bgfx.CLEAR_COLOR, 0, 1.0, 0);
		bgfx.touch(clearView);

		BGFXUniformCache.reset();
		setTextures.resize(0);
		__submitProgramUniforms();

		// What is drawn next has to come after the clear
		__viewBusy = true;
		__refreshView();
	}

	@:noCompletion public function __fillTexture(texture:TextureBase, fills:Array<Int>, position:Int):Void
	{
		var framebuffer = texture.__getFramebuffer(false, 0, 0);
		if (framebuffer == null) return;

		var width = texture.__width;
		var height = texture.__height;
		var view = __getFreeViewID();
		bgfx.setViewMode(view, BGFXViewMode.SEQUENTIAL);
		bgfx.setViewFrameBuffer(view, framebuffer);
		bgfx.setViewRect(view, 0, 0, width, height);

		// The first one covers everything
		if (position == 0 && fills[0] == 0 && fills[1] == 0 && fills[2] >= width && fills[3] >= height)
		{
			var color:lime.math.ARGB = fills[4];
			color.multiplyAlpha();
			bgfx.setViewClear(view, bgfx.CLEAR_COLOR, (color.r << 24) | (color.g << 16) | (color.b << 8) | color.a, 1.0, 0);
			position = 5;
		}
		else
			bgfx.setViewClear(view, 0, 0, 1.0, 0);
		bgfx.touch(view);

		if (__fillProgram == null)
		{
			__fillProgram = createProgram(GLSL);
			__fillProgram.uploadSources(FILL_VERTEX_SOURCE, FILL_FRAGMENT_SOURCE);
		}

		var count = Std.int((fills.length - position) / 5) * 6;

		if (count > 0 && __fillProgram.__shaderProgram != null)
		{
			if (__fillLayout == null)
			{
				__fillLayout = bgfx.createVertexLayout();
				__fillLayout.begin(bgfx.getRendererType());
				__fillLayout.add(BGFXAttrib.POSITION, 3, BGFXAttribType.FLOAT);
				__fillLayout.add(BGFXAttrib.TEXCOORD0, 4, BGFXAttribType.FLOAT);
				__fillLayout.end();
			}

			var up = bgfx.getCaps().originBottomLeft ? 1.0 : -1.0;
			var data = new Float32Array(count * 7);
			var i = 0;

			while (position < fills.length)
			{
				var left = fills[position] / width * 2 - 1;
				var top = (fills[position + 1] / height * 2 - 1) * up;
				var right = fills[position + 2] / width * 2 - 1;
				var bottom = (fills[position + 3] / height * 2 - 1) * up;
				var color:lime.math.ARGB = fills[position + 4];
				var alpha = color.a / 0xFF;

				for (corner in 0...6)
				{
					data[i] = (corner == 0 || corner == 2 || corner == 5) ? left : right;
					data[i + 1] = (corner == 0 || corner == 1 || corner == 3) ? top : bottom;
					data[i + 2] = 0;
					data[i + 3] = color.r / 0xFF * alpha;
					data[i + 4] = color.g / 0xFF * alpha;
					data[i + 5] = color.b / 0xFF * alpha;
					data[i + 6] = alpha;
					i += 7;
				}

				position += 5;
			}

			var buffer = bgfx.createVertexBuffer(bgfx.copy(data), __fillLayout);
			bgfx.setVertexBuffer(0, buffer);
			bgfx.setState(bgfx.STATE_WRITE_RGB | bgfx.STATE_WRITE_A, 0);
			bgfx.submit(view, __fillProgram.__shaderProgram, 0, bgfx.DISCARD_ALL);
			bgfx.destroyVertexBuffer(buffer);
		}

		BGFXUniformCache.reset();
		setTextures.resize(0);
		__submitProgramUniforms();

		// What is drawn next has to come after the fills
		__viewBusy = true;
		__refreshView();
	}

	@:noCompletion public function __copyRenderTarget(target:TextureBase, width:Int, height:Int):Bool
	{
		return __drawCopy(target, parent.__state.renderToTexture != null ? parent.__state.renderToTexture : __backBufferTexture, width, height);
	}

	@:noCompletion public function __copyBackBuffer(target:TextureBase, width:Int, height:Int):Bool
	{
		return __drawCopy(target, __backBufferTexture, width, height);
	}

	@:noCompletion private function __drawCopy(target:TextureBase, source:TextureBase, width:Int, height:Int):Bool
	{
		if (source == null || target == null || source == target) return false;
		if (source.__textureID == null || target.__textureID == null) return false;

		var framebuffer = target.__getFramebuffer(false, 0, 0);
		if (framebuffer == null) return false;

		if (!__drawCopyTo(framebuffer, width, height, source.__textureID, width / source.__width, height / source.__height)) return false;

		__viewBusy = true;
		__refreshView();

		return true;
	}

	@:noCompletion private function __drawCopyTo(framebuffer:Dynamic, width:Int, height:Int, source:BGFXTexture, scaleX:Float, scaleY:Float):Bool
	{
		if (__copyProgram == null)
		{
			__copyProgram = createProgram(GLSL);
			__copyProgram.uploadSources(COPY_VERTEX_SOURCE, PRESENT_FRAGMENT_SOURCE);
		}

		if (__copyProgram.__shaderProgram == null) return false;

		if (__copyVertexBuffer == null)
		{
			var top:Float = bgfx.getCaps().originBottomLeft ? 1.0 : 0.0;
			var bottom:Float = 1.0 - top;
			var vertexData = new Float32Array([
				-1.0, -1.0, 0.0, 0.0,           bottom,
				 3.0, -1.0, 0.0, 2.0,           bottom,
				-1.0,  3.0, 0.0, 0.0, top * 2.0 - bottom
			]);

			var layout = bgfx.createVertexLayout();
			layout.begin(bgfx.getRendererType());
			layout.add(BGFXAttrib.POSITION, 3, BGFXAttribType.FLOAT);
			layout.add(BGFXAttrib.TEXCOORD0, 2, BGFXAttribType.FLOAT);
			layout.end();

			__copyVertexBuffer = bgfx.createVertexBuffer(bgfx.copy(vertexData), layout);
		}

		var sampler = __copyProgram.__bgfxSamplers.get("openfl_Texture");
		var scale = __copyProgram.__bgfxUniforms.get("openfl_CopyScale");
		if (sampler == null || scale == null) return false;

		var copyView = __getFreeViewID();
		bgfx.setViewMode(copyView, BGFXViewMode.SEQUENTIAL);
		bgfx.setViewFrameBuffer(copyView, framebuffer);
		bgfx.setViewRect(copyView, 0, 0, width, height);
		bgfx.setViewClear(copyView, 0, 0, 1.0, 0);

		__copyScale[0] = scaleX;
		__copyScale[1] = scaleY;

		bgfx.setVertexBuffer(0, __copyVertexBuffer);
		bgfx.setTexture(sampler.samplerID, sampler.uniform, source, bgfx.SAMPLER_POINT | bgfx.SAMPLER_UVW_CLAMP);
		bgfx.setUniform(scale.uniform, __copyScale);
		bgfx.setState(bgfx.STATE_WRITE_RGB | bgfx.STATE_WRITE_A, 0);
		bgfx.submit(copyView, __copyProgram.__shaderProgram, 0, bgfx.DISCARD_ALL);

		BGFXUniformCache.reset();
		setTextures.resize(0);
		__submitProgramUniforms();

		return true;
	}

	@:noCompletion public function __getRenderTargetSize():Point
	{
		var target = parent.__state.renderToTexture;

		if (target == null) return new Point(__scaledBackBufferWidth, __scaledBackBufferHeight);

		return new Point(target.__width, target.__height);
	}

	public function setRenderToBackBuffer():Void
	{
		parent.__state.renderToTexture = null;

		__setViewId(__getFreeViewID());
		bgfx.setViewFrameBuffer(__currentViewId, parent.__state.__primaryBGFXFramebuffer);
		bgfx.setViewClear(__currentViewId, 0, 0, 1.0, 0);
	}

	@:noCompletion private function __updateBackBufferView():Void
	{
		if (__stage3D != null) return;

		var scaledWidth = __scaledBackBufferWidth;
		var scaledHeight = __scaledBackBufferHeight;

		if (scaledWidth <= 0 || scaledHeight <= 0) return;

		if (__backBufferTexture != null
			&& __backBufferTexture.__width == scaledWidth
			&& __backBufferTexture.__height == scaledHeight) return;

		if (__backBufferTexture != null) __backBufferTexture.dispose();

		__backBufferTexture = new RectangleTexture(parent, scaledWidth, scaledHeight, Context3DTextureFormat.RGBA, true, true);

		parent.__state.__primaryBGFXFramebuffer = __backBufferTexture.__getFramebuffer(parent.__state.backBufferEnableDepthAndStencil, __backBufferAntiAlias,
			0);

		__prepareBackbufferPresent();

		bgfx.setViewFrameBuffer(0, parent.__state.__primaryBGFXFramebuffer);
		bgfx.setViewRect(0, 0, 0, scaledWidth, scaledHeight);

		bgfx.setViewFrameBuffer(__currentViewId, parent.__state.__primaryBGFXFramebuffer);
		bgfx.setViewRect(__currentViewId, 0, 0, scaledWidth, scaledHeight);
		__drawViewRect.setTo(0, 0, scaledWidth, scaledHeight);
	}

	@:noCompletion private function __prepareBackbufferPresent():Void
	{
		if (__presentVertexBuffer == null) __presentVertexBuffer = createVertexBuffer(4, 5);

		var top:Float = bgfx.getCaps().originBottomLeft ? 1.0 : 0.0;
		var bottom:Float = bgfx.getCaps().originBottomLeft ? 0.0 : 1.0;
		var vertexData:Array<Float> = [
			 1.0, -1.0, 0.0, 1.0, bottom,
			-1.0, -1.0, 0.0, 0.0, bottom,
			 1.0,  1.0, 0.0, 1.0,    top,
			-1.0,  1.0, 0.0, 0.0,    top
		];

		__presentVertexBuffer.uploadFromArray(vertexData, 0, 20);

		if (__presentIndexBuffer == null)
		{
			__presentIndexBuffer = createIndexBuffer(6);

			var indexData:Array<UInt> = [0, 1, 2, 2, 1, 3];

			__presentIndexBuffer.uploadFromArray(indexData, 0, 6);
		}
	}

	@:noCompletion private function __presentBackBuffer():Void
	{
		if (__stage3D != null || __backBufferTexture == null || __presentVertexBuffer == null) return;

		if (__presentProgram == null)
		{
			__presentProgram = createProgram(GLSL);
			__presentProgram.uploadSources(PRESENT_VERTEX_SOURCE, PRESENT_FRAGMENT_SOURCE);
		}

		if (__presentProgram.__shaderProgram == null) return;

		__presenting = true;

		__setViewId(__getFreeViewID());
		bgfx.setViewFrameBuffer(__currentViewId, null);
		bgfx.setViewClear(__currentViewId, 0, 0, 1.0, 0);

		setTextures.resize(0);

		var state = parent.__state;
		var blendEquation = __blendEquation;
		__saveDrawState(state);

		setProgram(__presentProgram);

		setBlendFactors(ONE, ZERO);
		setColorMask(true, true, true, true);
		setCulling(NONE);
		setDepthTest(false, ALWAYS);
		setStencilActions();
		setStencilReferenceValue(0, 0, 0);
		setScissorRectangle(null);

		setSamplerStateAt(0, CLAMP, parent.__stage.renderScale < 1 ? Context3DTextureFilter.LINEAR : Context3DTextureFilter.NEAREST, MIPNONE);
		setTextureAt(0, __backBufferTexture);
		setVertexBufferAt(BGFXAttrib.POSITION, __presentVertexBuffer, 0, Context3DVertexBufferFormat.FLOAT_3);
		setVertexBufferAt(BGFXAttrib.TEXCOORD0, __presentVertexBuffer, 3, Context3DVertexBufferFormat.FLOAT_2);
		drawTriangles(__presentIndexBuffer);

		__restoreDrawState(state);
		__blendEquation = blendEquation;
		setTextures.resize(0);

		__presenting = false;
	}

	@:noCompletion private function __saveDrawState(state:Context3DState):Void
	{
		var saved = __savedDrawState;
		saved.program = state.program;
		saved.shader = state.shader;
		saved.blendSourceRGBFactor = state.blendSourceRGBFactor;
		saved.blendDestinationRGBFactor = state.blendDestinationRGBFactor;
		saved.blendSourceAlphaFactor = state.blendSourceAlphaFactor;
		saved.blendDestinationAlphaFactor = state.blendDestinationAlphaFactor;
		saved.colorMaskRed = state.colorMaskRed;
		saved.colorMaskGreen = state.colorMaskGreen;
		saved.colorMaskBlue = state.colorMaskBlue;
		saved.colorMaskAlpha = state.colorMaskAlpha;
		saved.culling = state.culling;
		saved.depthMask = state.depthMask;
		saved.depthCompareMode = state.depthCompareMode;
		saved.stencilTriangleFace = state.stencilTriangleFace;
		saved.stencilCompareMode = state.stencilCompareMode;
		saved.stencilPass = state.stencilPass;
		saved.stencilDepthFail = state.stencilDepthFail;
		saved.stencilFail = state.stencilFail;
		saved.stencilReferenceValue = state.stencilReferenceValue;
		saved.stencilReadMask = state.stencilReadMask;
		saved.stencilWriteMask = state.stencilWriteMask;
		saved.scissorEnabled = state.scissorEnabled;
		saved.scissorRectangle.copyFrom(state.scissorRectangle);
		saved.textures.resize(0);
		saved.samplerStates.resize(0);

		for (i => tex in state.textures)
			saved.textures[i] = tex;

		for (i => samp in state.samplerStates)
		{
			if (samp == null)
			{
				saved.samplerStates[i] = null;
				continue;
			}

			if (__savedDrawSamplers[i] == null) __savedDrawSamplers[i] = new SamplerState();
			__savedDrawSamplers[i].copyFrom(samp);
			saved.samplerStates[i] = __savedDrawSamplers[i];
		}
	}

	@:noCompletion private function __restoreDrawState(state:Context3DState):Void
	{
		var saved = __savedDrawState;
		state.program = saved.program;
		state.shader = saved.shader;
		state.blendSourceRGBFactor = saved.blendSourceRGBFactor;
		state.blendDestinationRGBFactor = saved.blendDestinationRGBFactor;
		state.blendSourceAlphaFactor = saved.blendSourceAlphaFactor;
		state.blendDestinationAlphaFactor = saved.blendDestinationAlphaFactor;
		state.colorMaskRed = saved.colorMaskRed;
		state.colorMaskGreen = saved.colorMaskGreen;
		state.colorMaskBlue = saved.colorMaskBlue;
		state.colorMaskAlpha = saved.colorMaskAlpha;
		state.culling = saved.culling;
		state.depthMask = saved.depthMask;
		state.depthCompareMode = saved.depthCompareMode;
		state.stencilTriangleFace = saved.stencilTriangleFace;
		state.stencilCompareMode = saved.stencilCompareMode;
		state.stencilPass = saved.stencilPass;
		state.stencilDepthFail = saved.stencilDepthFail;
		state.stencilFail = saved.stencilFail;
		state.stencilReferenceValue = saved.stencilReferenceValue;
		state.stencilReadMask = saved.stencilReadMask;
		state.stencilWriteMask = saved.stencilWriteMask;
		state.scissorEnabled = saved.scissorEnabled;
		state.scissorRectangle.copyFrom(saved.scissorRectangle);
		state.textures.resize(0);

		for (i => tex in saved.textures)
			state.textures[i] = tex;

		state.samplerStates.resize(saved.samplerStates.length);

		for (i => samp in state.samplerStates)
		{
			if (samp == null) state.samplerStates[i] = null;
			else if (state.samplerStates[i] == null) state.samplerStates[i] = samp.clone();
			else
				state.samplerStates[i].copyFrom(samp);
		}

		saved.program = null;
		saved.shader = null;
		saved.textures.resize(0);
		saved.samplerStates.resize(0);
	}

	public function setRenderToTexture(texture:TextureBase, enableDepthAndStencil:Bool = false, antiAlias:Int = 0, surfaceSelector:Int = 0):Void
	{
		parent.__state.renderToTexture = texture;
		parent.__state.renderToTextureDepthStencil = enableDepthAndStencil;
		parent.__state.renderToTextureAntiAlias = antiAlias;
		parent.__state.renderToTextureSurfaceSelector = surfaceSelector;

		if (texture == null)
		{
			setRenderToBackBuffer();
			return;
		}

		var framebuffer = texture.__getFramebuffer(enableDepthAndStencil, antiAlias, surfaceSelector);

		__setViewId(__getFreeViewID());
		bgfx.setViewFrameBuffer(__currentViewId, framebuffer);
		bgfx.setViewClear(__currentViewId, 0, 0, 1.0, 0);
	}

	public function setSamplerStateAt(sampler:Int, wrap:Context3DWrapMode, filter:Context3DTextureFilter, mipfilter:Context3DMipFilter):Void
	{
		// if (sampler < 0 || sampler > Context3D.MAX_SAMPLERS) {

		// 	throw new Error ("sampler out of range");

		// }

		if (parent.__state.samplerStates[sampler] == null)
		{
			parent.__state.samplerStates[sampler] = new SamplerState();
		}

		var state = parent.__state.samplerStates[sampler];
		state.wrap = wrap;
		state.filter = filter;
		state.mipfilter = mipfilter;
	}

	public function setScissorRectangle(rectangle:Rectangle):Void
	{
		if (rectangle != null)
		{
			parent.__state.scissorEnabled = true;
			parent.__state.scissorRectangle.copyFrom(rectangle);
		}
		else
		{
			parent.__state.scissorEnabled = false;
		}
	}

	public function setStencilActions(triangleFace:Context3DTriangleFace = FRONT_AND_BACK, compareMode:Context3DCompareMode = ALWAYS,
			actionOnBothPass:Context3DStencilAction = KEEP, actionOnDepthFail:Context3DStencilAction = KEEP,
			actionOnDepthPassStencilFail:Context3DStencilAction = KEEP):Void
	{
		parent.__state.stencilTriangleFace = triangleFace;
		parent.__state.stencilCompareMode = compareMode;
		parent.__state.stencilPass = actionOnBothPass;
		parent.__state.stencilDepthFail = actionOnDepthFail;
		parent.__state.stencilFail = actionOnDepthPassStencilFail;
	}

	public function setStencilReferenceValue(referenceValue:UInt, readMask:UInt = 0xFF, writeMask:UInt = 0xFF):Void
	{
		parent.__state.stencilReferenceValue = referenceValue;
		parent.__state.stencilReadMask = readMask;
		parent.__state.stencilWriteMask = writeMask;
	}

	public function setTextureAt(sampler:Int, texture:TextureBase):Void
	{
		parent.__state.textures[sampler] = texture;
	}

	public function setVertexBufferAt(index:Int, buffer:VertexBuffer3D, bufferOffset:Int = 0, format:Context3DVertexBufferFormat = FLOAT_4):Void
	{
		if (buffer == null) return;

		if (index == 0)
		{
			__vertexStreams.remove(buffer);
			__vertexStreams.unshift(buffer);
		}
		else if (__vertexStreams.indexOf(buffer) == -1)
		{
			__vertexStreams.push(buffer);
		}

		switch (format)
		{
			case BYTES_4:
				buffer.__queueAttrib(index, 4, BGFXAttribType.UINT8, true, false, bufferOffset);

			case FLOAT_4:
				buffer.__queueAttrib(index, 4, BGFXAttribType.FLOAT, false, false, bufferOffset);

			case FLOAT_3:
				buffer.__queueAttrib(index, 3, BGFXAttribType.FLOAT, false, false, bufferOffset);

			case FLOAT_2:
				buffer.__queueAttrib(index, 2, BGFXAttribType.FLOAT, false, false, bufferOffset);

			case FLOAT_1:
				buffer.__queueAttrib(index, 1, BGFXAttribType.FLOAT, false, false, bufferOffset);

			default:
				throw new IllegalOperationError();
		}
	}

	@:noCompletion private function __dispose():Void
	{
		parent.driverInfo += " (Disposed)";

		if (__stage3D != null)
		{
			__stage3D.__indexBuffer = null;
			__stage3D.__vertexBuffer = null;
			__stage3D.context3D = null;
			__stage3D = null;
		}

		__backBufferTexture = null;

		if (__emptyTexture != null)
		{
			bgfx.destroyTexture(__emptyTexture);
			__emptyTexture = null;
		}

		parent.__context = null;
		__renderStage3DProgram = null;
		__presentProgram = null;
		__presentVertexBuffer = null;
		__presentIndexBuffer = null;
		__copyProgram = null;
		__copyVertexBuffer = null;
		parent.__fragmentConstants = null;
		__frontBufferTexture = null;
		__positionScale = null;
		parent.__present = false;
		parent.__quadIndexBuffer = null;
		parent.__stage = null;
		parent.__vertexConstants = null;
	}

	@:noCompletion private function __drawTriangles(firstIndex:Int = 0, count:Int):Void
	{
		if (parent.__state.program == null || parent.__state.program.__shaderProgram == null || __vertexStreams.length == 0) return;

		if (parent.__state.renderToTexture == null && !__presenting)
		{
			if (parent.__stage.context3D == parent && parent.__stage.__renderer != null && !parent.__stage.__renderer.__cleared)
				parent.__stage.__renderer.__clear();
			if (!parent.__cleared) clear(0, 0, 0, 0, 1, 0, Context3DClearMask.COLOR);
		}

		__flush();

		__bindVertexStreams(count);

		bgfx.setState(__buildState(), 0);

		if (parent.__state.renderToTexture == null) parent.__backBufferDirty = true;

		bgfx.submit(__currentViewId, parent.__state.program.__shaderProgram, 0, bgfx.DISCARD_INDEX_BUFFER | bgfx.DISCARD_VERTEX_STREAMS);
		__viewBusy = true;
		__vertexStreams.resize(0);
	}

	@:noCompletion private function __flush():Void
	{
		__flushViewport();
		__flushScissor();
		__flushStencil();
		__flushTextures();
	}

	@:noCompletion private function __flushProgram():Void
	{
		// var shader = __state.shader;
		// var program = __state.program;

		// if (program != null && program.__format == AGAL)
		// {
		// 	__positionScale[1] = (__stage.context3D == this && __state.renderToTexture == null) ? 1.0 : -1.0;
		// 	program.__setPositionScale(__positionScale);
		// }
	}

	@:noCompletion private function __flushScissor():Void
	{
		if (!parent.__state.scissorEnabled)
		{
			__drawScissorEnabled = false;
			bgfx.setScissorCached();
			return;
		}

		var scissorX = Std.int(parent.__state.scissorRectangle.x);
		var scissorY = Std.int(parent.__state.scissorRectangle.y);
		var scissorWidth = Std.int(parent.__state.scissorRectangle.width);
		var scissorHeight = Std.int(parent.__state.scissorRectangle.height);

		// bgfx measures a scissor from the top of the target, but where the origin is at the bottom left, as on OpenGL,
		// openfl draws into textures bottom up, so their rows start at the bottom
		final target = parent.__state.renderToTexture;
		if (target != null && bgfx.getCaps().originBottomLeft)
		{
			scissorY = target.__height - scissorY - scissorHeight;
		}

		if (scissorX < 0)
		{
			scissorWidth += scissorX;
			scissorX = 0;
		}
		if (scissorY < 0)
		{
			scissorHeight += scissorY;
			scissorY = 0;
		}
		if (scissorWidth < 0) scissorWidth = 0;
		if (scissorHeight < 0) scissorHeight = 0;

		__drawScissorEnabled = true;
		__drawScissorRect.setTo(scissorX, scissorY, scissorWidth, scissorHeight);

		bgfx.setScissor(scissorX, scissorY, scissorWidth, scissorHeight);
	}

	@:noCompletion private function __setDrawViewRect(x:Int, y:Int, width:Int, height:Int):Void
	{
		if (__drawViewRect.x == x && __drawViewRect.y == y && __drawViewRect.width == width && __drawViewRect.height == height) return;

		__refreshView();
		__drawViewRect.setTo(x, y, width, height);
		bgfx.setViewRect(__currentViewId, x, y, width, height);
	}

	@:noCompletion private function __isDrawInvalid():Bool
	{
		if (__drawViewRect.isEmpty()) return true;
		if (!__drawScissorEnabled) return false;

		if (__drawViewRect.x < 0 || __drawViewRect.y < 0 || __drawViewRect.right > 0xFFFF || __drawViewRect.bottom > 0xFFFF) return true;
		if (__drawScissorRect.right > 0xFFFF || __drawScissorRect.bottom > 0xFFFF) return true;

		return !__drawViewRect.intersects(__drawScissorRect);
	}

	@:noCompletion private function __flushStencil():Void
	{
		// NOTE: OpenFL used glStencilMask(0xFF/0) on GL
		// BGFX does not expose any stencil mask functionality
		// Must make sure this doesn't cause any trouble

		if (parent.__state.stencilCompareMode == NEVER)
		{
			bgfx.setStencil(bgfx.STENCIL_NONE, bgfx.STENCIL_NONE);
			return;
		}

		var stencil:Int = bgfx.STENCIL_NONE;

		stencil |= __getStencilCompareMode(parent.__state.stencilCompareMode);
		stencil |= bgfx.stencilFuncRef(parent.__state.stencilReferenceValue);
		stencil |= bgfx.stencilFuncRmask(parent.__state.stencilReadMask);

		stencil |= __getBGFXStencilOpFailS(parent.__state.stencilFail);
		stencil |= __getBGFXStencilOpFailZ(parent.__state.stencilDepthFail);
		stencil |= __getBGFXStencilOpPassZ(parent.__state.stencilPass);

		switch (parent.__state.stencilTriangleFace)
		{
			case BACK:
				bgfx.setStencil(bgfx.STENCIL_NONE, stencil);
			case FRONT:
				bgfx.setStencil(stencil, bgfx.STENCIL_NONE);
			case FRONT_AND_BACK:
				bgfx.setStencil(stencil, stencil);
			default:
				bgfx.setStencil(bgfx.STENCIL_NONE, bgfx.STENCIL_NONE);
		}
	}

	@:noCompletion
	private var setTextures:Array<BGFXTexture> = [];

	// What a sampler without a texture reads: transparent black, as on Direct3D. OpenGL and Vulkan would keep the
	// texture of an earlier draw in the slot
	@:noCompletion private var __emptyTexture:Null<BGFXTexture> = null;

	@:noCompletion private function __flushTextures():Void
	{
		var samplers = parent.__state.program.__bgfxSamplersList;
		if (samplers != null)
		{
			for (i in 0...samplers.length)
			{
				var sampler = samplers[i];
				var samplerID = sampler.samplerID;
				var texture = parent.__state.textures[samplerID];
				__flushChannel(samplerID, texture);
				if (texture == null || texture.__textureID == null)
				{
					if (__emptyTexture == null)
						__emptyTexture = bgfx.createTexture2D(1, 1, false, 1, BGFXTextureFormat.RGBA8, Int64.make(0, 0), bgfx.copy(new UInt8Array(4)));

					setTextures[samplerID] = null;
					bgfx.setTexture(samplerID, sampler.uniform, __emptyTexture);
					continue;
				}

				if (setTextures[samplerID] == texture.__textureID) continue;

				setTextures[samplerID] = texture.__textureID;
				texture.__setSamplerState(parent.__state.samplerStates[samplerID]);
				bgfx.setTexture(samplerID, sampler.uniform, texture.__textureID, texture.__samplerStateFlags);
			}
		}
	}

	// Set for every draw: bgfx would otherwise keep the values of an earlier one
	@:noCompletion private function __flushChannel(samplerID:Int, texture:TextureBase):Void
	{
		final uniforms = parent.__state.program.__bgfxUniforms;
		final scale = uniforms.get("openfl_ChannelScale");
		final add = uniforms.get("openfl_ChannelAdd");
		final bitmap = uniforms.get("bitmap");
		if (scale == null || add == null || bitmap == null || bitmap.samplerID != samplerID) return;

		final channel:Int = texture == null ? 0 : texture.__channel;
		final color:Float = channel == "W".code || channel == "G".code ? 1 : 0;
		final alpha:Float = channel == "W".code || channel == "K".code ? 1 : 0;
		__channelScale[0] = __channelScale[1] = __channelScale[2] = color;
		__channelScale[3] = alpha;
		__channelAdd[3] = channel == "G".code ? 1 : 0;
		bgfx.setUniform(scale.uniform, __channelScale);
		bgfx.setUniform(add.uniform, __channelAdd);
	}

	@:noCompletion private var __channelScale:Float32Array = new Float32Array(4);
	@:noCompletion private var __channelAdd:Float32Array = new Float32Array(4);

	@:noCompletion private function __flushViewport():Void
	{
		if (parent.__state.renderToTexture == null)
		{
			if (!__presenting && __stage3D == null && __backBufferTexture != null)
			{
				__setDrawViewRect(0, 0, __scaledBackBufferWidth, __scaledBackBufferHeight);
			}
			else if (parent.__stage.context3D == parent)
			{
				var scaledBackBufferWidth = parent.backBufferWidth;
				var scaledBackBufferHeight = parent.backBufferHeight;
				var x = __stage3D == null ? 0 : Std.int(__stage3D.x);
				var y = Std.int((parent.__stage.window.height * parent.__stage.window.scale) - scaledBackBufferHeight - (__stage3D == null ? 0 : __stage3D.y));
				__setDrawViewRect(x, y, scaledBackBufferWidth, scaledBackBufferHeight);
			}
			else
			{
				__setDrawViewRect(0, 0, parent.backBufferWidth, parent.backBufferHeight);
			}
		}
		else
		{
			final target = parent.__state.renderToTexture;
			__setDrawViewRect(0, 0, target.__width, target.__height);
		}
	}

	@:noCompletion private function __getGLBlend(blendFactor:Context3DBlendFactor):Int
	{
		// bgfx blends are int64 so can't have a global function for these stuff :/

		return 0;
	}

	@:noCompletion private function __getGLCompareMode(mode:Context3DCompareMode):Int
	{
		// bgfx depth tests are int64 so can't have a global function for these stuff :/

		return 0;
	}

	@:noCompletion private function __getGLStencilAction(action:Context3DStencilAction):Int
	{
		// bgfx needs multiple methods for different types of stencil results

		return 0;
	}

	@:noCompletion private function __getBGFXStencilOpFailS(action:Context3DStencilAction):Int
	{
		return switch (action)
		{
			case DECREMENT_SATURATE: bgfx.STENCIL_OP_FAIL_S_DECRSAT;
			case DECREMENT_WRAP: bgfx.STENCIL_OP_FAIL_S_DECR;
			case INCREMENT_SATURATE: bgfx.STENCIL_OP_FAIL_S_INCRSAT;
			case INCREMENT_WRAP: bgfx.STENCIL_OP_FAIL_S_INCR;
			case INVERT: bgfx.STENCIL_OP_FAIL_S_INVERT;
			case KEEP: bgfx.STENCIL_OP_FAIL_S_KEEP;
			case SET: bgfx.STENCIL_OP_FAIL_S_REPLACE;
			case ZERO: bgfx.STENCIL_OP_FAIL_S_ZERO;
			default: bgfx.STENCIL_OP_FAIL_S_KEEP;
		}
	}

	@:noCompletion private function __getBGFXStencilOpFailZ(action:Context3DStencilAction):Int
	{
		return switch (action)
		{
			case DECREMENT_SATURATE: bgfx.STENCIL_OP_FAIL_Z_DECRSAT;
			case DECREMENT_WRAP: bgfx.STENCIL_OP_FAIL_Z_DECR;
			case INCREMENT_SATURATE: bgfx.STENCIL_OP_FAIL_Z_INCRSAT;
			case INCREMENT_WRAP: bgfx.STENCIL_OP_FAIL_Z_INCR;
			case INVERT: bgfx.STENCIL_OP_FAIL_Z_INVERT;
			case KEEP: bgfx.STENCIL_OP_FAIL_Z_KEEP;
			case SET: bgfx.STENCIL_OP_FAIL_Z_REPLACE;
			case ZERO: bgfx.STENCIL_OP_FAIL_Z_ZERO;
			default: bgfx.STENCIL_OP_FAIL_Z_KEEP;
		}
	}

	@:noCompletion private function __getBGFXStencilOpPassZ(action:Context3DStencilAction):Int
	{
		return switch (action)
		{
			case DECREMENT_SATURATE: bgfx.STENCIL_OP_PASS_Z_DECRSAT;
			case DECREMENT_WRAP: bgfx.STENCIL_OP_PASS_Z_DECR;
			case INCREMENT_SATURATE: bgfx.STENCIL_OP_PASS_Z_INCRSAT;
			case INCREMENT_WRAP: bgfx.STENCIL_OP_PASS_Z_INCR;
			case INVERT: bgfx.STENCIL_OP_PASS_Z_INVERT;
			case KEEP: bgfx.STENCIL_OP_PASS_Z_KEEP;
			case SET: bgfx.STENCIL_OP_PASS_Z_REPLACE;
			case ZERO: bgfx.STENCIL_OP_PASS_Z_ZERO;
			default: bgfx.STENCIL_OP_PASS_Z_KEEP;
		}
	}

	@:noCompletion private function __getStencilCompareMode(cmp:Context3DCompareMode):Int
	{
		return switch (cmp)
		{
			case ALWAYS:
				bgfx.STENCIL_TEST_ALWAYS;
			case EQUAL:
				bgfx.STENCIL_TEST_EQUAL;
			case GREATER:
				bgfx.STENCIL_TEST_GREATER;
			case GREATER_EQUAL:
				bgfx.STENCIL_TEST_GEQUAL;
			case LESS:
				bgfx.STENCIL_TEST_LESS;
			case LESS_EQUAL:
				bgfx.STENCIL_TEST_LEQUAL;
			case NEVER:
				bgfx.STENCIL_TEST_NEVER;
			case NOT_EQUAL:
				bgfx.STENCIL_TEST_NOTEQUAL;
		}
	}

	@:noCompletion private function __getGLTriangleFace(face:Context3DTriangleFace):Int
	{
		// bgfx culling is int64 so can't have a global function for these stuff :/
		return 0;
	}

	@:noCompletion private function __renderStage3D(stage3D:Stage3D):Void
	{
		// Assume this is the primary Context3D

		var context = stage3D.context3D;

		if (context != null
			&& context != parent
			&& context.__backend.__frontBufferTexture != null
			&& stage3D.visible
			&& parent.backBufferHeight > 0
			&& parent.backBufferWidth > 0)
		{
			// if (!__stage.__renderer.__cleared) __stage.__renderer.__clear ();

			if (__renderStage3DProgram == null)
			{
				var vertexAssembler = new AGALMiniAssembler();
				vertexAssembler.assemble(Context3DProgramType.VERTEX, "m44 op, va0, vc0\n" + "mov v0, va1");

				var fragmentAssembler = new AGALMiniAssembler();
				fragmentAssembler.assemble(Context3DProgramType.FRAGMENT, "tex ft1, v0, fs0 <2d,nearest,nomip>\n" + "mov oc, ft1");

				__renderStage3DProgram = createProgram();
				__renderStage3DProgram.upload(vertexAssembler.agalcode, fragmentAssembler.agalcode);
			}

			setProgram(__renderStage3DProgram);

			setBlendFactors(ONE, ZERO);
			setColorMask(true, true, true, true);
			setCulling(NONE);
			setDepthTest(false, ALWAYS);
			setStencilActions();
			setStencilReferenceValue(0, 0, 0);
			setScissorRectangle(null);

			setTextureAt(0, context.__backend.__frontBufferTexture);
			setVertexBufferAt(0, stage3D.__vertexBuffer, 0, Context3DVertexBufferFormat.FLOAT_3);
			setVertexBufferAt(1, stage3D.__vertexBuffer, 3, Context3DVertexBufferFormat.FLOAT_2);
			setProgramConstantsFromMatrix(Context3DProgramType.VERTEX, 0, stage3D.__renderTransform, true);
			drawTriangles(stage3D.__indexBuffer);

			parent.__present = true;
		}
	}

	// Need to make a Context3DBlendEqation instead of relying on GL's
	@:noCompletion private static inline var GL_FUNC_ADD:Int = 0x8006;
	@:noCompletion private static inline var GL_MIN:Int = 0x8007;
	@:noCompletion private static inline var GL_MAX:Int = 0x8008;
	@:noCompletion private static inline var GL_FUNC_SUBTRACT:Int = 0x800A;
	@:noCompletion private static inline var GL_FUNC_REVERSE_SUBTRACT:Int = 0x800B;

	@:noCompletion private var __blendEquation:Int64 = GL_FUNC_ADD;

	@:noCompletion private function __setGLBlendEquation(value:Int):Void
	{
		__blendEquation = switch (value)
		{
			case GL_FUNC_SUBTRACT: bgfx.STATE_BLEND_EQUATION_SUB;
			case GL_FUNC_REVERSE_SUBTRACT: bgfx.STATE_BLEND_EQUATION_REVSUB;
			case GL_MIN: bgfx.STATE_BLEND_EQUATION_MIN;
			case GL_MAX: bgfx.STATE_BLEND_EQUATION_MAX;
			default: bgfx.STATE_BLEND_EQUATION_ADD;
		}
	}

	// Get & Set Methods

	@:noCompletion private function get_totalGPUMemory():Float
	{
		var stats = bgfx.getStats();

		if (stats.gpuMemoryUsed > 0)
		{
			__memoryCurrentAvailable = stats.gpuMemoryMax - stats.gpuMemoryUsed;

			return stats.gpuMemoryUsed * 1024;
		}
		return 0;
	}

	@:noCompletion private function get___scaledBackBufferWidth():Int
	{
		// The stage renders into a texture shrunk by Stage.renderScale, which the present pass stretches to the window
		if (__stage3D == null) return Std.int(parent.backBufferWidth * parent.__stage.renderScale);
		return parent.backBufferWidth;
	}

	@:noCompletion private function get___scaledBackBufferHeight():Int
	{
		if (__stage3D == null) return Std.int(parent.backBufferHeight * parent.__stage.renderScale);
		return parent.backBufferHeight;
	}
}
