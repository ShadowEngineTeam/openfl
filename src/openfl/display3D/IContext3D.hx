package openfl.display3D;

#if !openfl_2d_only
import openfl.display.Stage3D;
import openfl.display3D.textures.CubeTexture;
import openfl.geom.Matrix3D;
#end
import lime.graphics.BGFXRenderContext;
import openfl.Vector;
import openfl.display.BitmapData;
import openfl.display.Shader;
import openfl.display3D.textures.ASTCTexture;
import openfl.display3D.textures.BCTexture;
import openfl.display3D.textures.MultiBufferTexture;
import openfl.display3D.textures.RectangleTexture;
import openfl.display3D.textures.Texture;
import openfl.display3D.textures.TextureBase;
import openfl.geom.Point;
import openfl.geom.Rectangle;
import openfl.utils.ByteArray;

interface IContext3D
{
	public var bgfx:BGFXRenderContext;
	public var totalGPUMemory(get, never):Float;

	private var __bgfxDepthFormat(get, never):Int;
	private var __maxTextureMaxAnisotropy:Float;
	private var __textureMaxAnisotropy:Int;

	#if !openfl_2d_only
	private var __frontBufferTexture:RectangleTexture;
	#end

	public function configureBackBuffer(width:Int, height:Int, antiAlias:Int, enableDepthAndStencil:Bool = true, wantsBestResolution:Bool = false,
		wantsBestResolutionOnBrowserZoom:Bool = false):Void;
	public function clear(red:Float = 0, green:Float = 0, blue:Float = 0, alpha:Float = 1, depth:Float = 1, stencil:UInt = 0,
		mask:UInt = Context3DClearMask.ALL):Void;
	public function present():Void;
	public function awaitForPresent():Void;
	public function dispose(recreate:Bool = true):Void;
	public function drawTriangles(indexBuffer:IndexBuffer3D, firstIndex:Int = 0, numTriangles:Int = -1):Void;
	public function drawToBitmapData(destination:BitmapData, srcRect:Rectangle = null, destPoint:Point = null):Void;

	public function createProgram(format:Context3DProgramFormat = #if openfl_2d_only GLSL #else AGAL #end):Program3D;
	public function createVertexBuffer(numVertices:Int, data32PerVertex:Int, bufferUsage:Context3DBufferUsage = STATIC_DRAW):VertexBuffer3D;
	public function createIndexBuffer(numIndices:Int, bufferUsage:Context3DBufferUsage = STATIC_DRAW):IndexBuffer3D;
	public function createTexture(width:Int, height:Int, format:Context3DTextureFormat, optimizeForRenderToTexture:Bool, streamingLevels:Int = 0):Texture;
	public function createRectangleTexture(width:Int, height:Int, format:Context3DTextureFormat, optimizeForRenderToTexture:Bool):RectangleTexture;
	#if !openfl_2d_only
	public function createCubeTexture(size:Int, format:Context3DTextureFormat, optimizeForRenderToTexture:Bool, streamingLevels:Int = 0):CubeTexture;
	#end
	public function createASTCTexture(data:ByteArray, isSRGB:Bool = false, isHDR:Bool = false):ASTCTexture;
	public function isASTCSupported():Bool;
	public function createBCTexture(data:ByteArray):BCTexture;
	public function createMultiBufferTexture(width:Int, height:Int, formats:Array<Context3DTextureFormat>):MultiBufferTexture;

	public function setProgram(program:Program3D):Void;
	#if !openfl_2d_only
	public function setProgramConstantsFromByteArray(programType:Context3DProgramType, firstRegister:Int, numRegisters:Int, data:ByteArray,
		byteArrayOffset:UInt):Void;
	public function setProgramConstantsFromMatrix(programType:Context3DProgramType, firstRegister:Int, matrix:Matrix3D, transposedMatrix:Bool = false):Void;
	public function setProgramConstantsFromVector(programType:Context3DProgramType, firstRegister:Int, data:Vector<Float>, numRegisters:Int = -1):Void;
	public function setProgramConstantsFromArray(programType:Context3DProgramType, firstRegister:Int, data:Array<Float>, numRegisters:Int = -1):Void;
	#end
	public function setVertexBufferAt(index:Int, buffer:VertexBuffer3D, bufferOffset:Int = 0, format:Context3DVertexBufferFormat = FLOAT_4):Void;
	public function setTextureAt(sampler:Int, texture:TextureBase):Void;
	public function setSamplerStateAt(sampler:Int, wrap:Context3DWrapMode, filter:Context3DTextureFilter, mipfilter:Context3DMipFilter):Void;

	public function setRenderToTexture(texture:TextureBase, enableDepthAndStencil:Bool = false, antiAlias:Int = 0, surfaceSelector:Int = 0):Void;
	public function setRenderToBackBuffer():Void;

	public function setBlendFactors(sourceFactor:Context3DBlendFactor, destinationFactor:Context3DBlendFactor):Void;
	private function setBlendFactorsSeparate(sourceRGBFactor:Context3DBlendFactor, destinationRGBFactor:Context3DBlendFactor,
		sourceAlphaFactor:Context3DBlendFactor, destinationAlphaFactor:Context3DBlendFactor):Void;
	public function setColorMask(red:Bool, green:Bool, blue:Bool, alpha:Bool):Void;
	public function setCulling(triangleFaceToCull:Context3DTriangleFace):Void;
	#if !openfl_2d_only
	public function setDepthTest(depthMask:Bool, passCompareMode:Context3DCompareMode):Void;
	#end
	public function setScissorRectangle(rectangle:Rectangle):Void;
	public function setStencilActions(triangleFace:Context3DTriangleFace = FRONT_AND_BACK, compareMode:Context3DCompareMode = ALWAYS,
		actionOnBothPass:Context3DStencilAction = KEEP, actionOnDepthFail:Context3DStencilAction = KEEP,
		actionOnDepthPassStencilFail:Context3DStencilAction = KEEP):Void;
	public function setStencilReferenceValue(referenceValue:UInt, readMask:UInt = 0xFF, writeMask:UInt = 0xFF):Void;

	private function __clear(useScissor:Bool, red:Float = 0, green:Float = 0, blue:Float = 0, alpha:Float = 1, depth:Float = 1, stencil:UInt = 0,
		mask:UInt = Context3DClearMask.ALL):Void;
	private function __flush():Void;
	private function __flushProgram():Void;
	private function __flushTextures():Void;
	private function __flushFramebuffer():Void;
	private function __flushViewport():Void;
	private function __drawTriangles(firstIndex:Int = 0, count:Int):Void;
	#if !openfl_2d_only
	private function __renderStage3D(stage3D:Stage3D):Void;
	#end
	private function __dispose():Void;
	private function __setGLBlend(enable:Bool):Void;
	private function __setGLBlendEquation(value:Int):Void;
	private function __setGLScissorTest(enable:Bool):Void;
	private function __copyRenderTarget(target:TextureBase, width:Int, height:Int):Bool;
	private function __copyBackBuffer(target:TextureBase, width:Int, height:Int):Bool;
}
