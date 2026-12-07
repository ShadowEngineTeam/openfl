package openfl.display3D;

/**
	Defines the values to use for specifying a Program3D source format.
**/
enum abstract Context3DProgramFormat(Null<Int>)
{
	/**
		The program will use the AGAL (Adobe Graphics Assembly Language) format
	**/
	#if !openfl_2d_only
	public var AGAL = 0;
	#end

	/**
		The program will use the GLSL (GL Shader Language) format
	**/
	public var GLSL = 1;

	@:from private static function fromString(value:String):Context3DProgramFormat
	{
		return switch (value)
		{
			#if !openfl_2d_only
			case "agal": AGAL;
			#end
			case "glsl": GLSL;
			default: null;
		}
	}

	@:to private function toString():String
	{
		return switch (cast this : Context3DProgramFormat)
		{
			#if !openfl_2d_only
			case Context3DProgramFormat.AGAL: "agal";
			#end
			case Context3DProgramFormat.GLSL: "glsl";
			default: null;
		}
	}
}
