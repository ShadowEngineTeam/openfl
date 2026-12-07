package openfl.display;

import lime.graphics.bgfx.BGFXProgram;
import lime.graphics.bgfx.BGFXShader;
import lime.graphics.bgfx.BGFXUniform;
import lime.graphics.bgfx.BGFXUniformInfo;
import lime.graphics.bgfx.BGFXUniformType;
import lime.utils.Float32Array;
import lime.utils.Log;
import openfl.Lib;
import openfl.display3D.Context3DMipFilter;
import openfl.display3D.Context3DTextureFilter;
import openfl.display3D.Context3DWrapMode;
import openfl.display._internal.ShaderBuffer;
import openfl.display3D.Context3D;
import openfl.display3D.Context3DMipFilter;
import openfl.display3D.Context3DTextureFilter;
import openfl.display3D.Context3DWrapMode;
import openfl.display3D.Program3D;
import openfl.utils.ByteArray;

/**
	// TODO: Document GLSL Shaders
	A Shader instance represents a Pixel Bender shader kernel in ActionScript.
	To use a shader in your application, you create a Shader instance for it.
	You then use that Shader instance in the appropriate way according to the
	effect you want to create. For example, to use the shader as a filter, you
	assign the Shader instance to the `shader` property of a ShaderFilter
	object.
	A shader defines a function that executes on all the pixels in an image,
	one pixel at a time. The result of each call to the function is the output
	color at that pixel coordinate in the image. A shader can specify one or
	more input images, which are images whose content can be used in
	determining the output of the function. A shader can also specify one or
	more parameters, which are input values that can be used in calculating
	the function output. In a single shader execution, the input and parameter
	values are constant. The only thing that varies is the coordinate of the
	pixel whose color is the function result. Shader function calls for
	multiple output pixel coordinates execute in parallel to improve shader
	execution performance.

	The shader bytecode can be loaded at run time using a URLLoader instance.
	The following example demonstrates loading a shader bytecode file at run
	time and linking it to a Shader instance.

	```as3
	var loader:URLLoader = new URLLoader();
	loader.dataFormat = URLLoaderDataFormat.BINARY;
	loader.addEventListener(Event.COMPLETE, onLoadComplete);
	loader.load(new URLRequest("myShader.pbj"));
	var shader:Shader;

	function onLoadComplete(event:Event):void {
		// Create a new shader and set the loaded data as its bytecode
		shader = new Shader();
		shader.byteCode = loader.data;

		// You can also pass the bytecode to the Shader() constructor like this:
		// shader = new Shader(loader.data);

		// do something with the shader
	}
	```

	You can also embed the shader into the SWF at compile time using the
	`[Embed]` metadata tag. The `[Embed]` metadata tag is only available if
	you use the Flex SDK to compile the SWF. The `[Embed]` tag's `source`
	parameter points to the shader file, and its `mimeType` parameter is
	`"application/octet-stream"`, as in this example:

	```as3
	[Embed(source="myShader.pbj", mimeType="application/octet-stream)] var MyShaderClass:Class;

	// ...

	// create a new shader and set the embedded shader as its bytecode var
	shaderShader = new Shader();
	shader.byteCode = new MyShaderClass();

	// You can also pass the bytecode to the Shader() constructor like this:
	// var shader:Shader = new Shader(new MyShaderClass());

	// do something with the shader
	```

	In either case, you link the raw shader (the `URLLoader.data` property or
	an instance of the `[Embed]` data class) to the Shader instance. As the
	previous examples demonstrate, you can do this in two ways. You can pass
	the shader bytecode as an argument to the `Shader()` constructor.
	Alternatively, you can set it as the Shader instance's `byteCode`
	property.

	Once a Shader instance is created, it can be used in one of several ways:

	* A shader fill: The output of the shader is used as a fill for content
	drawn with the drawing API. Pass the Shader instance as an argument to the
	`Graphics.beginShaderFill()` method.
	* A shader filter: The output of the shader is used as a graphic filter
	applied to a display object. Assign the Shader instance to the `shader`
	property of a ShaderFilter instance.
	* A blend mode: The output of the shader is rendered as the blending
	between two overlapping display objects. Assign the Shader instance to the
	`blendShader` property of the upper of the two display objects.
	* Background shader processing: The shader executes in the background,
	avoiding the possibility of freezing the display, and dispatches an event
	when processing is complete. Assign the Shader instance to the `shader`
	property of a ShaderJob instance.

	Shader fills, filters, and blends are not supported under GPU rendering.

	**Mobile Browser Support:** This feature is not supported in mobile
	browsers.

	_Adobe AIR profile support:_ This feature is supported on all desktop operating
	systems, but it is not supported on all mobile devices. It is not
	supported on AIR for TV devices. See
	[AIR Profile Support](https://help.adobe.com/en_US/air/build/WS144092a96ffef7cc16ddeea2126bb46b82f-8000.html)
	for more information regarding API support across multiple profiles.
**/
@:access(openfl.display3D.Context3D)
@:access(openfl.display3D.Program3D)
@:access(openfl.display.ShaderInput)
@:access(openfl.display.ShaderParameter)
@:access(openfl.display.Stage)
@:access(openfl.events.UncaughtErrorEvents)
// #if (!display && !macro)
#if !macro
@:autoBuild(openfl.utils._internal.ShaderMacro.build())
#end
class Shader
{
	/**
		The raw shader bytecode for this Shader instance.
	**/
	public var byteCode(null, default):ByteArray;

	/**
		Provides access to parameters, input images, and metadata for the
		Shader instance. ShaderParameter objects representing parameters for
		the shader, ShaderInput objects representing the input images for the
		shader, and other values representing the shader's metadata are
		dynamically added as properties of the `data` property object when the
		Shader instance is created. Those properties can be used to introspect
		the shader and to set parameter and input values.
		For information about accessing and manipulating the dynamic
		properties of the `data` object, see the ShaderData class description.
	**/
	public var data(get, set):ShaderData;

	/**
		Get or set the GLSL version used in the header when compiling with GLSL.

		@default The default value is determined at compile time.
	**/
	public static var glVersion(get, never):String;

	/**
		Provides additional `#extension` directives to insert in the vertex and fragment shaders.

		Example:
		```
		@:glExtensions([{name: "OES_standard_derivatives", behavior: "require"}])
		@:glVertexExtensions([{name: "OES_standard_derivatives", behavior: "require"}])
		@:glFragmentExtensions([{name: "OES_standard_derivatives", behavior: "require"}])
		```
	**/
	public var glVertexExtensions(get, set):Array<{name:String, behavior:String}>;

	public var glFragmentExtensions(get, set):Array<{name:String, behavior:String}>;

	/**
		The default GLSL vertex header, before being applied to the vertex source.
	**/
	public var glFragmentHeaderRaw(get, null):String;

	/**
		The default GLSL vertex body, before being applied to the vertex source.
	**/
	public var glFragmentBodyRaw(get, null):String;

	/**
		The default GLSL fragment source, before `#pragma` values are replaced.
	**/
	public var glFragmentSourceRaw(get, null):String;

	/**
		Get or set the fragment source used when compiling with GLSL.

		This property is not available on the Flash target.
	**/
	public var glFragmentSource(get, set):String;

	/**
		The compiled shader program if available.

		This property is not available on the Flash target.
	**/
	public var shaderProgram(get, never):Dynamic;

	/**
		The default GLSL vertex header, before being applied to the vertex source.
	**/
	public var glVertexHeaderRaw(get, null):String;

	/**
		The default GLSL vertex body, before being applied to the vertex source.
	**/
	public var glVertexBodyRaw(get, null):String;

	/**
		The default GLSL vertex source, before `#pragma` values are replaced.
	**/
	public var glVertexSourceRaw(get, null):String;

	/**
		Get or set the vertex source used when compiling with GLSL.

		This property is not available on the Flash target.
	**/
	public var glVertexSource(get, set):String;

	/**
		The precision of math operations performed by the shader.
		The set of possible values for the `precisionHint` property is defined
		by the constants in the ShaderPrecision class.

		The default value is `ShaderPrecision.FULL`. Setting the precision to
		`ShaderPrecision.FAST` can speed up math operations at the expense of
		precision.

		Full precision mode (`ShaderPrecision.FULL`) computes all math
		operations to the full width of the IEEE 32-bit floating standard and
		provides consistent behavior on all platforms. In this mode, some math
		operations such as trigonometric and exponential functions can be
		slow.

		Fast precision mode (`ShaderPrecision.FAST`) is designed for maximum
		performance but does not work consistently on different platforms and
		individual CPU configurations. In many cases, this level of precision
		is sufficient to create graphic effects without visible artifacts.

		The precision mode selection affects the following shader operations.
		These operations are faster on an Intel processor with the SSE
		instruction set:

		* `sin(x)`
		* `cos(x)`
		* `tan(x)`
		* `asin(x)`
		* `acos(x)`
		* `atan(x)`
		* `atan(x, y)`
		* `exp(x)`
		* `exp2(x)`
		* `log(x)`
		* `log2(x)`
		* `pow(x, y)`
		* `reciprocal(x)`
		* `sqrt(x)`
	**/
	public var precisionHint:ShaderPrecision;

	/**
		The compiled Program3D if available.

		This property is not available on the Flash target.
	**/
	public var program:Program3D;

	/**
	 * Wether to process the fragment and vertex strings in runtime.
	 */
	public var process(default, null):Bool = true;

	@:noCompletion private var __alpha:ShaderParameter<Float>;
	@:noCompletion private var __bitmap:ShaderInput<BitmapData>;
	@:noCompletion private var __blendMode:ShaderParameter<Int>;
	@:noCompletion private var __blendBitmap:ShaderInput<BitmapData>;
	@:noCompletion private var __blendBitmapTransform:ShaderParameter<Float>;
	@:noCompletion private var __blendBitmapMerge:ShaderInput<BitmapData>;
	@:noCompletion private var __blendBitmapMergeTransform:ShaderParameter<Float>;
	@:noCompletion private var __colorMultiplier:ShaderParameter<Float>;
	@:noCompletion private var __colorOffset:ShaderParameter<Float>;
	@:noCompletion private var __context:Context3D;
	@:noCompletion private var __data:ShaderData;
	@:noCompletion private var __glVertexExtensions:Array<{name:String, behavior:String}>;
	@:noCompletion private var __glFragmentExtensions:Array<{name:String, behavior:String}>;
	@:noCompletion private var __glVersion:String;
	@:noCompletion private var __glFragmentHeaderRaw:String;
	@:noCompletion private var __glFragmentBodyRaw:String;
	@:noCompletion private var __glFragmentSourceRaw:String;
	@:noCompletion private var __glFragmentSource:String;
	@:noCompletion private var __glSourceDirty:Bool;
	@:noCompletion private var __glVertexHeaderRaw:String;
	@:noCompletion private var __glVertexBodyRaw:String;
	@:noCompletion private var __glVertexSourceRaw:String;
	@:noCompletion private var __glVertexSource:String;
	@:noCompletion private var __hasColorTransform:ShaderParameter<Bool>;
	@:noCompletion private var __inputBitmapData:Array<ShaderInput<BitmapData>>;
	@:noCompletion private var __isGenerated:Bool;
	@:noCompletion private var __matrix:ShaderParameter<Float>;
	@:noCompletion private var __numPasses:Int;
	@:noCompletion private var __paramBool:Array<ShaderParameter<Bool>>;
	@:noCompletion private var __paramFloat:Array<ShaderParameter<Float>>;
	@:noCompletion private var __paramInt:Array<ShaderParameter<Int>>;
	@:noCompletion private var __position:ShaderParameter<Float>;
	@:noCompletion private var __textureCoord:ShaderParameter<Float>;
	@:noCompletion private var __texture:ShaderInput<BitmapData>;
	@:noCompletion private var __textureSize:ShaderParameter<Float>;
	@:noCompletion private var __fieldList:Array<String> = null;
	@:noCompletion private var __processOnly:Bool = false;
	@:noCompletion private var __processedFragmentSource:String = '';
	@:noCompletion private var __processedVertexSource:String = '';

	/**
		Creates a new Shader instance.

		@param code The raw shader bytecode to link to the Shader.
	**/
	public function new(code:ByteArray = null, ?process:Bool = true)
	{
		this.process = process;

		byteCode = code;
		precisionHint = FULL;

		__glSourceDirty = true;
		__numPasses = 1;
		__data = new ShaderData(code);
	}

	@:noCompletion private function __clearUseArray():Void
	{
		for (parameter in __paramBool)
		{
			parameter.__useArray = false;
		}

		for (parameter in __paramFloat)
		{
			parameter.__useArray = false;
		}

		for (parameter in __paramInt)
		{
			parameter.__useArray = false;
		}
	}

	// private function __clone ():Shader {
	// var classType = Type.getClass (this);
	// var shader = Type.createInstance (classType, []);
	// for (input in __inputBitmapData) {
	// 	if (input.input != null) {
	// 		var field = Reflect.field (shader.data, input.name);
	// 		field.channels = input.channels;
	// 		field.height = input.height;
	// 		field.input = input.input;
	// 		field.smoothing = input.smoothing;
	// 		field.width = input.width;
	// 	}
	// }
	// for (param in __paramBool) {
	// 	if (param.value != null) {
	// 		Reflect.field (shader.data, param.name).value = param.value.copy ();
	// 	}
	// }
	// for (param in __paramFloat) {
	// 	if (param.value != null) {
	// 		Reflect.field (shader.data, param.name).value = param.value.copy ();
	// 	}
	// }
	// for (param in __paramInt) {
	// 	if (param.value != null) {
	// 		Reflect.field (shader.data, param.name).value = param.value.copy ();
	// 	}
	// }
	// return shader;
	// }
	@:noCompletion private function __disable():Void {}

	@:noCompletion private function __enable():Void
	{
		__init();
	}

	@:noCompletion private function __init():Void
	{
		if (__data == null)
		{
			__data = cast new ShaderData(null);
		}

		if (__glFragmentSource != null && __glVertexSource != null && (program == null || __glSourceDirty))
		{
			__initGL();
		}
	}

	@:noCompletion private function __applyFragData(src:String):String
	{
		// We replace the original main with a new one that calls it
		src = ~/\bvoid\s+main\s*\(/g.replace(src, "void openfl_main(");
		// ShaderToy ports often name it through a macro: #define mainImage main
		src = ~/^(\s*#\s*define\s+\w+\s+)main(\s*(\/\/.*)?)$/gm.replace(src, "$1openfl_main$2");

		// replace gl_FragColor with custom global new vector
		src = ~/\bgl_FragColor\b/g.replace(src, "openfl_FragColorMain");

		// Add the frag data write at the bottom of the main funciton
		// use gl_FragData[0] only if it isn't a GraphicsShader
		var res:String = "vec4 openfl_FragColorMain = vec4(0.0, 0.0, 0.0, 0.0);\n";
		res += src;
		res += "\nvoid main()\n{\n";
		res += "\topenfl_main();\n";
		res += "\tgl_FragData[0] = openfl_FragColorMain;\n";
		res += "#ifdef OPENFL_GRAPHICS_SHADER\n";
		res += "\tif (sampleAttachment)\n{\n";
		res += "\tgl_FragData[1] = openfl_FragColorMain;\n}\n";
		res += "\telse\n{\n";
		res += "\tgl_FragData[1] = vec4(0.0);\n}\n";
		res += "#endif\n";
		res += "}\n";

		return res;
	}

	@:noCompletion private function __fragmentSourceForProgram():String
	{
		final source:String = glFragmentSource;
		return source == null || ~/gl_FragData\s*\[\s*[0-9]/.match(source) ? source : __applyFragData(source);
	}

	@:noCompletion private function __initGL():Void
	{
		if ((__glSourceDirty || __paramBool == null) && !__processOnly)
		{
			__glSourceDirty = false;
			program = null;

			__inputBitmapData = new Array();
			__paramBool = new Array();
			__paramFloat = new Array();
			__paramInt = new Array();

			__processGLData(glVertexSource, "attribute");
			__processGLData(glVertexSource, "in");
			__processGLData(glVertexSource, "uniform");
			__processGLData(glFragmentSource, "uniform");
		}

		if (__context != null && program == null)
		{
			// bgfx gets the raw sources and converts them itself (see `Program3D.uploadSources`)
			var vertex:String = '';
			var fragment:String = '';

			__processedVertexSource = vertex += glVertexSource;
			// do NOT mess with the frag data if the shader has it's own!
			__processedFragmentSource = fragment += __fragmentSourceForProgram();

			var id = vertex + fragment;

			if (__context.__programs.exists(id) && !__processOnly)
			{
				program = __context.__programs.get(id);
			}
			else
			{
				if (!__processOnly)
				{
					program = __context.createProgram(GLSL);

					if (Lib.current.stage.__uncaughtErrorEvents.__enabled)
					{
						try
						{
							program.uploadSources(vertex, fragment);
						}
						catch (e:Dynamic)
						{
							Lib.current.stage.__handleError(e);
						}
					}
					else
						program.uploadSources(vertex, fragment);

					__context.__programs.set(id, program);
				}
			}

			if (__processOnly) return;

			if (program != null)
			{
				for (input in __inputBitmapData)
				{
					var sampler = program.__bgfxSamplers.get(input.name);
					input.__bgfxSamplerID = (sampler != null && sampler.samplerID != null) ? sampler.samplerID : -1;
				}

				for (parameter in __paramBool)
				{
					var uniform = program.__bgfxUniforms.get(parameter.name);
					if (uniform == null) uniform = program.__bgfxUniforms.get(parameter.name + "_internal");
					parameter.__bgfxUniform = uniform;
				}

				for (parameter in __paramFloat)
				{
					var uniform = program.__bgfxUniforms.get(parameter.name);
					if (uniform == null) uniform = program.__bgfxUniforms.get(parameter.name + "_internal");
					parameter.__bgfxUniform = uniform;

					var attribIndex = program.__scc.getAttribIndex(parameter.name);
					if (attribIndex >= 0)
					{
						parameter.index = attribIndex;
						var useArrayUniform = program.__bgfxUniforms.get(parameter.name + "_useArray");
						if (useArrayUniform != null) parameter.__bgfxUseArrayUniform = useArrayUniform;
					}
				}

				for (parameter in __paramInt)
				{
					var uniform = program.__bgfxUniforms.get(parameter.name);
					if (uniform == null) uniform = program.__bgfxUniforms.get(parameter.name + "_internal");
					parameter.__bgfxUniform = uniform;
				}
			}
		}
	}

	@:noCompletion private function get_shaderProgram():Dynamic
	{
		return program != null ? program.__shaderProgram : null;
	}

	@:noCompletion private function __processGLData(source:String, storageType:String):Void
	{
		var position, name, type, regex;

		if (storageType == "uniform")
		{
			regex = ~/uniform ([A-Za-z0-9]+) ([A-Za-z0-9_]+)/;
		}
		else if (storageType == "in")
		{
			regex = ~/in ([A-Za-z0-9]+) ([A-Za-z0-9_]+)/;
		}
		else
		{
			regex = ~/attribute ([A-Za-z0-9]+) ([A-Za-z0-9_]+)/;
		}

		var lastMatch = 0;

		while (regex.matchSub(source, lastMatch))
		{
			type = regex.matched(1);
			name = regex.matched(2);

			if (StringTools.startsWith(name, "gl_"))
			{
				continue;
			}

			var isUniform = (storageType == "uniform");

			if (StringTools.startsWith(type, "sampler"))
			{
				var input = new ShaderInput<BitmapData>();
				input.name = name;
				input.__isUniform = isUniform;
				__inputBitmapData.push(input);

				switch (name)
				{
					case "openfl_Texture":
						__texture = input;
					case "bitmap":
						__bitmap = input;
					case "openfl_BlendBitmap":
						__blendBitmap = input;
					case "openfl_BlendBitmapMerge":
						__blendBitmapMerge = input;
					default:
				}

				Reflect.setField(__data, name, input);

				try
				{
					if (__isGenerated) Reflect.setField(this, name, input);
					if (__isGenerated && thisHasField(name)) Reflect.setProperty(this, name, input);
				}
				catch (e:Dynamic)
				{
					Log.debug('Failed to set field $name: $e');
				}
			}
			else if (!Reflect.hasField(__data, name) || Reflect.field(__data, name) == null)
			{
				var parameterType:ShaderParameterType = switch (type)
				{
					case "bool": BOOL;
					case "double", "float": FLOAT;
					case "int", "uint": INT;
					case "bvec2": BOOL2;
					case "bvec3": BOOL3;
					case "bvec4": BOOL4;
					case "ivec2", "uvec2": INT2;
					case "ivec3", "uvec3": INT3;
					case "ivec4", "uvec4": INT4;
					case "vec2", "dvec2": FLOAT2;
					case "vec3", "dvec3": FLOAT3;
					case "vec4", "dvec4": FLOAT4;
					case "mat2", "mat2x2": MATRIX2X2;
					case "mat2x3": MATRIX2X3;
					case "mat2x4": MATRIX2X4;
					case "mat3x2": MATRIX3X2;
					case "mat3", "mat3x3": MATRIX3X3;
					case "mat3x4": MATRIX3X4;
					case "mat4x2": MATRIX4X2;
					case "mat4x3": MATRIX4X3;
					case "mat4", "mat4x4": MATRIX4X4;
					default: null;
				}

				var length = switch (parameterType)
				{
					case BOOL2, INT2, FLOAT2: 2;
					case BOOL3, INT3, FLOAT3: 3;
					case BOOL4, INT4, FLOAT4, MATRIX2X2: 4;
					case MATRIX3X3: 9;
					case MATRIX4X4: 16;
					default: 1;
				}

				var arrayLength = switch (parameterType)
				{
					case MATRIX2X2: 2;
					case MATRIX3X3: 3;
					case MATRIX4X4: 4;
					default: 1;
				}

				switch (parameterType)
				{
					case BOOL, BOOL2, BOOL3, BOOL4:
						var parameter = new ShaderParameter<Bool>();
						parameter.name = name;
						parameter.type = parameterType;
						parameter.__arrayLength = arrayLength;
						parameter.__isBool = true;
						parameter.__isUniform = isUniform;
						parameter.__length = length;
						__paramBool.push(parameter);

						if (name == "openfl_HasColorTransform")
						{
							__hasColorTransform = parameter;
						}

						Reflect.setField(__data, name, parameter);

						try
						{
							if (__isGenerated) Reflect.setField(this, name, parameter);
							if (__isGenerated && thisHasField(name)) Reflect.setProperty(this, name, parameter);
						}
						catch (e:Dynamic)
						{
							Log.debug('Failed to set field $name: $e');
						}

					case INT, INT2, INT3, INT4:
						var parameter = new ShaderParameter<Int>();
						parameter.name = name;
						parameter.type = parameterType;
						parameter.__arrayLength = arrayLength;
						parameter.__isInt = true;
						parameter.__isUniform = isUniform;
						parameter.__length = length;
						__paramInt.push(parameter);

						if (name == "openfl_BlendMode")
						{
							__blendMode = parameter;
						}

						Reflect.setField(__data, name, parameter);

						try
						{
							if (__isGenerated) Reflect.setField(this, name, parameter);
							if (__isGenerated && thisHasField(name)) Reflect.setProperty(this, name, parameter);
						}
						catch (e:Dynamic)
						{
							Log.debug('Failed to set field $name: $e');
						}
					default:
						var parameter = new ShaderParameter<Float>();
						parameter.name = name;
						parameter.type = parameterType;
						parameter.__arrayLength = arrayLength;

						if (arrayLength > 0) parameter.__uniformMatrix = new Float32Array(arrayLength * arrayLength);

						parameter.__isFloat = true;
						parameter.__isUniform = isUniform;
						parameter.__length = length;
						__paramFloat.push(parameter);

						if (StringTools.startsWith(name, "openfl_"))
						{
							switch (name)
							{
								case "openfl_Alpha": __alpha = parameter;
								case "openfl_ColorMultiplier": __colorMultiplier = parameter;
								case "openfl_ColorOffset": __colorOffset = parameter;
								case "openfl_Matrix": __matrix = parameter;
								case "openfl_Position": __position = parameter;
								case "openfl_TextureCoord": __textureCoord = parameter;
								case "openfl_TextureSize": __textureSize = parameter;
								case "openfl_BlendBitmapTransform": __blendBitmapTransform = parameter;
								case "openfl_BlendBitmapMergeTransform": __blendBitmapMergeTransform = parameter;
								default:
							}
						}

						Reflect.setField(__data, name, parameter);

						try
						{
							if (__isGenerated) Reflect.setField(this, name, parameter);
							if (__isGenerated && thisHasField(name)) Reflect.setProperty(this, name, parameter);
						}
						catch (e:Dynamic)
						{
							Log.debug('Failed to set field $name: $e');
						}
				}
			}

			position = regex.matchedPos();
			lastMatch = position.pos + position.len;
		}
	}

	@:noCompletion private function __update():Void
	{
		if (program != null)
		{
			__updateGL();
		}
	}

	@:noCompletion private function __updateFromBuffer(shaderBuffer:ShaderBuffer, bufferOffset:Int):Void
	{
		if (program != null)
		{
			__updateGLFromBuffer(shaderBuffer, bufferOffset);
		}
	}

	@:noCompletion private function __updateGL():Void
	{
		for (input in __inputBitmapData)
		{
			if (input.__bgfxSamplerID >= 0) input.__updateGL(__context, input.__bgfxSamplerID);
		}

		for (parameter in __paramBool)
		{
			parameter.__updateGL(__context);
		}

		for (parameter in __paramFloat)
		{
			parameter.__updateGL(__context);
		}

		for (parameter in __paramInt)
		{
			parameter.__updateGL(__context);
		}
	}

	@:noCompletion private function __updateGLFromBuffer(shaderBuffer:ShaderBuffer, bufferOffset:Int):Void
	{
		var input:ShaderInput<BitmapData>;
		var inputData:BitmapData;
		var inputFilter:Context3DTextureFilter;
		var inputMipFilter:Context3DMipFilter;
		var inputWrap:Context3DWrapMode;

		for (i in 0...shaderBuffer.inputCount)
		{
			input = shaderBuffer.inputRefs[i];
			inputData = shaderBuffer.inputs[i];
			inputFilter = shaderBuffer.inputFilter[i];
			inputMipFilter = shaderBuffer.inputMipFilter[i];
			inputWrap = shaderBuffer.inputWrap[i];

			if (inputData == null && (input == __blendBitmap || input == __blendBitmapMerge)) inputData = input.input;

			if (input.__bgfxSamplerID >= 0)
			{
				if (inputData != null) input.__updateGL(__context, input.__bgfxSamplerID, inputData, inputFilter, inputMipFilter, inputWrap);
				else
					__context.setTextureAt(input.__bgfxSamplerID, null);
			}
		}

		var boolIndex = 0;
		var floatIndex = 0;
		var intIndex = 0;

		var boolCount = shaderBuffer.paramBoolCount;
		var floatCount = shaderBuffer.paramFloatCount;
		var paramData = shaderBuffer.paramData;

		var boolRef:ShaderParameter<Bool>;
		var floatRef:ShaderParameter<Float>;
		var intRef:ShaderParameter<Int>;
		var hasOverride:Bool;
		// Every override openfl adds is named `openfl_*`, and parameters already carry that
		// classification from `set_name`. When it holds, a custom shader's own uniforms - which are
		// most of them in a runtime shader - skip the name scan below entirely instead of running a
		// string compare against each override on every draw call.
		var skipNonInternal:Bool = shaderBuffer.overrideAllInternal;
		var overrideBoolValue:Array<Bool> = null;
		var overrideFloatValue:Array<Float> = null;
		var overrideIntValue:Array<Int> = null;

		for (i in 0...shaderBuffer.paramCount)
		{
			hasOverride = false;

			if (i < boolCount)
			{
				boolRef = shaderBuffer.paramRefs_Bool[boolIndex];

				if (!skipNonInternal || boolRef.__internal)
				{
					for (j in 0...shaderBuffer.overrideBoolCount)
					{
						if (boolRef.name == shaderBuffer.overrideBoolNames[j])
						{
							overrideBoolValue = shaderBuffer.overrideBoolValues[j];
							hasOverride = true;
							break;
						}
					}
				}

				if (hasOverride)
				{
					boolRef.__updateGL(__context, overrideBoolValue);
				}
				else
				{
					boolRef.__updateGLFromBuffer(__context, paramData, shaderBuffer.paramPositions[i], shaderBuffer.paramLengths[i], bufferOffset);
				}

				boolIndex++;
			}
			else if (i < boolCount + floatCount)
			{
				floatRef = shaderBuffer.paramRefs_Float[floatIndex];

				if (!skipNonInternal || floatRef.__internal)
				{
					for (j in 0...shaderBuffer.overrideFloatCount)
					{
						if (floatRef.name == shaderBuffer.overrideFloatNames[j])
						{
							overrideFloatValue = shaderBuffer.overrideFloatValues[j];
							hasOverride = true;
							break;
						}
					}
				}

				if (hasOverride)
				{
					floatRef.__updateGL(__context, overrideFloatValue);
				}
				else
				{
					floatRef.__updateGLFromBuffer(__context, paramData, shaderBuffer.paramPositions[i], shaderBuffer.paramLengths[i], bufferOffset);
				}

				floatIndex++;
			}
			else
			{
				intRef = shaderBuffer.paramRefs_Int[intIndex];

				if (!skipNonInternal || intRef.__internal)
				{
					for (j in 0...shaderBuffer.overrideIntCount)
					{
						if (intRef.name == shaderBuffer.overrideIntNames[j])
						{
							overrideIntValue = cast shaderBuffer.overrideIntValues[j];
							hasOverride = true;
							break;
						}
					}
				}

				if (hasOverride)
				{
					intRef.__updateGL(__context, overrideIntValue);
				}
				else
				{
					intRef.__updateGLFromBuffer(__context, paramData, shaderBuffer.paramPositions[i], shaderBuffer.paramLengths[i], bufferOffset);
				}

				intIndex++;
			}
		}
	}

	@:noCompletion private function thisHasField(name:String)
	{
		// Reflect.hasField(this, name) is REALLY expensive so we cache the result.
		if (__fieldList == null)
		{
			__fieldList = Reflect.fields(this).concat(Type.getInstanceFields(Type.getClass(this)));
		}
		return __fieldList.indexOf(name) != -1;
	}

	// Get & Set Methods
	@:noCompletion private function get_data():ShaderData
	{
		if (__glSourceDirty || __data == null)
		{
			__init();
		}

		return __data;
	}

	@:noCompletion private function set_data(value:ShaderData):ShaderData
	{
		return __data = cast value;
	}

	@:noCompletion private function get_glFragmentHeaderRaw():String
	{
		return __glFragmentHeaderRaw;
	}

	@:noCompletion private function get_glFragmentBodyRaw():String
	{
		return __glFragmentBodyRaw;
	}

	@:noCompletion private function get_glFragmentSourceRaw():String
	{
		return __glFragmentSourceRaw;
	}

	@:noCompletion private function get_glFragmentSource():String
	{
		return __glFragmentSource;
	}

	// bgfx takes GLSL 1.20 and converts it for whichever renderer runs
	@:noCompletion private static function get_glVersion():String
	{
		return "120";
	}

	@:noCompletion private function get_glVertexExtensions():Array<{name:String, behavior:String}>
	{
		return __glVertexExtensions;
	}

	@:noCompletion private function get_glFragmentExtensions():Array<{name:String, behavior:String}>
	{
		return __glFragmentExtensions;
	}

	@:noCompletion private function set_glFragmentSource(value:String):String
	{
		if (value != __glFragmentSource)
		{
			__glSourceDirty = true;
		}

		return __glFragmentSource = value;
	}

	@:noCompletion private function set_glVertexExtensions(value:Array<{name:String, behavior:String}>):Array<{name:String, behavior:String}>
	{
		if (value != __glVertexExtensions)
		{
			__glSourceDirty = true;
		}

		return __glVertexExtensions = value;
	}

	@:noCompletion private function set_glFragmentExtensions(value:Array<{name:String, behavior:String}>):Array<{name:String, behavior:String}>
	{
		if (value != __glFragmentExtensions)
		{
			__glSourceDirty = true;
		}

		return __glFragmentExtensions = value;
	}

	@:noCompletion private function get_glVertexHeaderRaw():String
	{
		return __glVertexHeaderRaw;
	}

	@:noCompletion private function get_glVertexBodyRaw():String
	{
		return __glVertexBodyRaw;
	}

	@:noCompletion private function get_glVertexSourceRaw():String
	{
		return __glVertexSourceRaw;
	}

	@:noCompletion private function get_glVertexSource():String
	{
		return __glVertexSource;
	}

	@:noCompletion private function set_glVertexSource(value:String):String
	{
		if (value != __glVertexSource)
		{
			__glSourceDirty = true;
		}

		return __glVertexSource = value;
	}
}

