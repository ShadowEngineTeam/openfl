package openfl.display3D._internal;

import openfl.display3D._internal.GLSLTokenizer;

using StringTools;

/**
 * Utility class to convert GLSL shaders into BGFX ShaderC shaders.
 */
@:noDebug
@:nullSafety
class ShaderCConverter
{
	static final ATTRIBUTE_SEMANTICS:Map<String, String> = [
		"openfl_Position" => "POSITION",
		"openfl_TextureCoord" => "TEXCOORD0",
		"openfl_ColorMultiplier" => "COLOR0",
		"openfl_ColorOffset" => "COLOR1",
		"openfl_Alpha" => "COLOR2"
	];

	static final ATTRIBUTE_FIELD:Map<String, String> = [
		"openfl_Alpha" => "x",
		"openfl_ColorMultiplier" => "y",
		"openfl_ColorOffset" => "z"
	];

	static final VARYING_TYPES:Array<String> = ["float", "vec2", "vec3", "vec4"];
	static final PASSTHROUGH_UNIFORMS:Array<String> = ["vec4", "mat3", "mat4"];

	static final VECTOR_SIZES:Map<String, Int> = ["vec2" => 2, "vec3" => 3, "vec4" => 4];
	static final UVECTOR_SIZES:Map<String, Int> = ["uvec2" => 2, "uvec3" => 3, "uvec4" => 4];
	static final MATRIX_SIZES:Map<String, Int> = ["mat2" => 2, "mat3" => 3, "mat4" => 4];
	static final RESERVED_IDENTIFIERS:Map<String, Bool> = [
		"point" => true,
		"line" => true,
		"lineadj" => true,
		"triangle" => true,
		"triangleadj" => true,
		"matrix" => true,
		"vector" => true,
		"string" => true,
		"pass" => true,
		"technique" => true,
		"compile" => true,
		"register" => true,
		"packoffset" => true,
		"snorm" => true,
		"unorm" => true,
		"cbuffer" => true,
		"tbuffer" => true,
		"sampler" => true,
		"dword" => true,
		"row_major" => true,
		"column_major" => true,
		"nointerpolation" => true,
		"noperspective" => true,
		"groupshared" => true,
		"globallycoherent" => true,
		"export" => true,
		"precise" => true,
		"linear" => true,
		"sample" => true,
		"half" => true,
		"double" => true,
		"input" => true,
		"output" => true,
		"filter" => true,
		"sizeof" => true,
		"cast" => true,
		"namespace" => true,
		"using" => true,
		"common" => true,
		"partition" => true,
		"active" => true,
		"superp" => true,
		"fixed" => true,
		"long" => true,
		"short" => true,
		"external" => true,
		"interface" => true,
		"public" => true,
		"class" => true,
		"union" => true,
		"enum" => true,
		"typedef" => true,
		"template" => true,
		"this" => true,
		"goto" => true,
		"asm" => true,
		"inline" => true,
		"noinline" => true,
		"volatile" => true,
		"static" => true,
		"extern" => true,
		"unsigned" => true,
		"packed" => true,
		"resource" => true
	];

	final VOID_MAIN:EReg = ~/void\s+main\s*\(\s*void\s*\)/g;
	final BLANK_LINES:EReg = ~/\n[ \t]*\n/g;
	final MACRO_DEFINE:EReg = ~/^\s*#\s*define\s+([A-Za-z_][A-Za-z0-9_]*)/;

	public var mappedUniforms:Map<String, String>;
	public var samplersIDs:Map<String, Int>;

	var roles:Map<String, DeclarationRole>;
	var types:Map<String, String>;
	var dynamicSemantics:Map<String, String>;
	var nextTexcoordSlot:Int;

	var inputs:Array<String> = [];
	var outputs:Array<String> = [];
	var fragmentVaryings:Array<{name:String, type:String}> = [];
	var constructorHelpers:Map<String, Bool> = new Map<String, Bool>();
	var samplerCount:Int = 0;
	var sharedUseArrayEmitted:Bool = false;
	var usedConstMacro:Bool = false;
	var usedGlobalMacro:Bool = false;
	var uniformRemaps:Array<String> = [];
	var tokenizedSource:Null<String> = null;
	var tokenizedTokens:Array<Token> = [];

	// Names the source also uses after a dot (`color.r`), and the uniforms that had to take
	// another macro name because of it. See `remapUniform`.
	var fieldNames:Array<String> = [];
	var aliasedUniforms:Map<String, String> = new Map<String, String>();
	var definesTexture:Bool = false;

	public function new()
	{
		mappedUniforms = new Map<String, String>();
		samplersIDs = new Map<String, Int>();
		roles = new Map<String, DeclarationRole>();
		types = new Map<String, String>();
		dynamicSemantics = new Map<String, String>();
		nextTexcoordSlot = 1;
	}

	public function generateVaryingDef(vertexSource:String, fragmentSource:String):String
	{
		collectDeclarations(vertexSource, true);
		collectDeclarations(fragmentSource, false);
		clearTokens();

		var results:String = '';

		final varyingNames:Array<String> = filterNames(Varying);
		final attributeNames:Array<String> = [for (name in roles.keys()) if (roles[name] != Varying) name];
		attributeNames.sort(Reflect.compare);

		var slot:Int = 0;
		for (name in varyingNames)
		{
			final type:Null<String> = types[name];
			if (type == null) continue;

			results += '$type $name : TEXCOORD$slot = ${defaultValue(type)};\n';
			slot++;
		}

		if (varyingNames.length > 0 && attributeNames.length > 0) results += '\n';

		for (name in attributeNames)
		{
			final semantic:Null<String> = getAttribSemantic(name);
			final type:Null<String> = types[name];
			if (semantic == null || type == null) continue;

			results += '$type ${getAttribBGFXName(name)} : $semantic;\n';
		}

		return results;
	}

	public function convertShaderSource(source:String, isVertex:Bool):String
	{
		inputs = [];
		outputs = [];
		fragmentVaryings = [];
		constructorHelpers = new Map<String, Bool>();
		samplerCount = 0;
		sharedUseArrayEmitted = false;
		usedConstMacro = false;
		usedGlobalMacro = false;
		uniformRemaps = [];
		aliasedUniforms = new Map<String, String>();

		source = normalize(source);
		source = rewriteStructConstructors(source);
		source = rewriteSwizzles(source);
		source = renameReservedIdentifiers(source);
		definesTexture = ~/^\s*#\s*define\s+texture\b/m.match(source);
		source = rewriteMethodsCalls(source);
		source = rewriteMatrixProducts(source);
		source = rewriteVectorComparisons(source);
		fieldNames = findFieldNames(source);
		source = remapDeclarations(source, isVertex);
		source = renameShadowedUniforms(source);
		source = renameAliasedUniforms(source);
		source = checkMacroRedefinitions(source);
		source = fixConstInitializers(source);
		source = applyGlobalQualifiers(source);

		if (!isVertex)
		{
			source = promoteFragmentVaryings(source);
			source = promoteFragmentCoord(source);
		}

		final header:String = buildHeader(source);
		source = collapseBlankLines(source);

		clearTokens();

		return header + source;
	}

	public function getAttribIndex(name:String):Int
	{
		final semantic:Null<String> = getAttribSemantic(name);
		if (semantic == null) return -1;

		if (semantic.startsWith("TEXCOORD"))
		{
			final slot:Null<Int> = Std.parseInt(semantic.substr(8));
			return slot == null ? -1 : 10 + (slot : Int);
		}

		return switch (semantic)
		{
			case "POSITION": 0;
			case "COLOR0": 4;
			case "COLOR1": 5;
			case "COLOR2": 6;
			default: -1;
		}
	}

	public function dispose():Void
	{
		mappedUniforms.clear();
		samplersIDs.clear();
		roles.clear();
		types.clear();
		dynamicSemantics.clear();

		inputs = [];
		outputs = [];
		fragmentVaryings = [];
		constructorHelpers.clear();
		uniformRemaps = [];
		clearTokens();
	}

	function collectDeclarations(source:String, isVertex:Bool):Void
	{
		for (declaration in findDeclarations(source))
		{
			if (!VARYING_TYPES.contains(declaration.type)) continue;

			for (name in declaration.names)
			{
				types.set(name, declaration.type);

				if (isVertex && declaration.qualifier == ATTRIBUTE) roles.set(name, classifyAttribute(name));
				else if (declaration.qualifier != UNIFORM) roles.set(name, Varying);
			}
		}
	}

	function classifyAttribute(name:String):DeclarationRole
	{
		if (ATTRIBUTE_FIELD.exists(name)) return DualAttribute;

		if (ATTRIBUTE_SEMANTICS.exists(name)) return Attribute;

		if (!dynamicSemantics.exists(name)) dynamicSemantics.set(name, 'TEXCOORD${nextTexcoordSlot++}');

		return DynamicAttribute;
	}

	function findDeclarations(source:String):Array<Declaration>
	{
		final tokens:Array<Token> = tokenize(source);
		final declarations:Array<Declaration> = [];

		var depth:Int = 0;
		var i:Int = 0;

		while (i < tokens.length)
		{
			final token:Token = tokens[i];

			switch (token.type)
			{
				case LEFT_BRACE:
					depth++;
				case RIGHT_BRACE:
					depth--;
				default:
			}

			if (depth > 0 || !isQualifier(token.type))
			{
				i++;
				continue;
			}

			final end:Int = findStatementEnd(tokens, i);
			if (end == -1 || end < i + 3)
			{
				i++;
				continue;
			}

			final names:Array<String> = [];
			for (j in i + 2...end)
			{
				if (tokens[j].type == IDENTIFIER && (j == i + 2 || tokens[j - 1].type == COMMA)) names.push(tokens[j].data);
			}

			if (names.length == 0)
			{
				i++;
				continue;
			}

			declarations.push({
				qualifier: token.type,
				type: tokens[i + 1].data,
				names: names,
				start: tokenStart(token),
				end: tokenEnd(tokens[end])
			});

			i = end + 1;
		}

		return declarations;
	}

	inline function isQualifier(type:TokenType):Bool
	{
		return switch (type)
		{
			case ATTRIBUTE, VARYING, UNIFORM, IN, OUT: true;
			default: false;
		}
	}

	function findStatementEnd(tokens:Array<Token>, start:Int):Int
	{
		for (i in start...tokens.length)
		{
			switch (tokens[i].type)
			{
				case SEMICOLON:
					return i;
				case LEFT_BRACE, LEFT_PAREN:
					return -1;
				default:
			}
		}

		return -1;
	}

	function remapDeclarations(source:String, isVertex:Bool):String
	{
		final edits:Array<SourceEdit> = [];

		for (declaration in findDeclarations(source))
		{
			final text:String = switch (declaration.qualifier)
			{
				case UNIFORM: remapUniforms(declaration);
				case ATTRIBUTE: isVertex ? remapAttributes(declaration) : '';
				default: remapVaryings(declaration, isVertex);
			}

			edits.push({start: declaration.start, end: declaration.end, text: text});
		}

		return applyEdits(source, edits);
	}

	function renameReservedIdentifiers(source:String):String
	{
		final interfaceNames:Array<String> = [];

		var names:Array<String> = [];
		findDeclarations(source).map(d -> names = names.concat(d.names));
		for (name in names)
			interfaceNames.push(name);

		final edits:Array<SourceEdit> = [];

		for (token in tokenize(source))
		{
			switch (token.type)
			{
				case IDENTIFIER, TYPE_NAME, FIELD_SELECTION, RESERVED_KEYWORD:
				default:
					continue;
			}

			if (!RESERVED_IDENTIFIERS.exists(token.data) || interfaceNames.contains(token.data)) continue;

			edits.push({start: tokenStart(token), end: tokenEnd(token), text: '${token.data}_r'});
		}

		return applyEdits(source, edits);
	}

	function renameShadowedUniforms(source:String):String
	{
		if (!mappedUniforms.keys().hasNext() && !samplersIDs.keys().hasNext()) return source;

		final tokens:Array<Token> = tokenize(source);
		final members:Map<Int, Bool> = findStructMembers(tokens);
		final edits:Array<SourceEdit> = [];

		var depth:Int = 0;

		for (i in 0...tokens.length)
		{
			final token:Token = tokens[i];

			switch (token.type)
			{
				case LEFT_BRACE:
					depth++;
				case RIGHT_BRACE:
					depth--;
				default:
			}

			if (token.type != IDENTIFIER || members.exists(i)) continue;

			// A local named like a sampler hides it in its own initializer once bgfx turns the sampler into a variable
			if (!mappedUniforms.exists(token.data) && !(depth > 0 && samplersIDs.exists(token.data))) continue;
			if (i == 0 || i + 1 >= tokens.length || !isTypeToken(tokens[i - 1])) continue;

			final scopeEnd:Int = switch (tokens[i + 1].type)
			{
				case COMMA, RIGHT_PAREN, LEFT_BRACKET if (depth == 0): findFunctionEnd(tokens, i);
				case EQUAL, SEMICOLON, COMMA, LEFT_BRACKET if (depth > 0): findBlockEnd(tokens, i);
				default: -1;
			}

			if (scopeEnd == -1) continue;

			// The declaration's own initializer still sees the outer name
			final scopeStart:Int = tokens[i + 1].type == EQUAL ? findInitializerEnd(tokens, i + 2) : i + 1;

			edits.push({start: tokenStart(token), end: tokenEnd(token), text: '${token.data}_local'});

			for (j in scopeStart...scopeEnd)
			{
				if (tokens[j].type == IDENTIFIER && tokens[j].data == token.data) edits.push({
					start: tokenStart(tokens[j]),
					end: tokenEnd(tokens[j]),
					text: '${token.data}_local'
				});
			}
		}

		return applyEdits(source, edits);
	}

	function findInitializerEnd(tokens:Array<Token>, start:Int):Int
	{
		var depth:Int = 0;

		for (i in start...tokens.length)
		{
			switch (tokens[i].type)
			{
				case LEFT_PAREN, LEFT_BRACKET, LEFT_BRACE:
					depth++;
				case RIGHT_PAREN, RIGHT_BRACKET, RIGHT_BRACE:
					if (depth == 0) return i;
					depth--;
				case COMMA, SEMICOLON if (depth == 0):
					return i;
				default:
			}
		}

		return tokens.length;
	}

	// Struct members are only reached through field selections, so a member named like a uniform keeps its name
	function findStructMembers(tokens:Array<Token>):Map<Int, Bool>
	{
		final members:Map<Int, Bool> = new Map<Int, Bool>();

		for (i in 0...tokens.length)
		{
			if (tokens[i].type != STRUCT) continue;

			var open:Int = i + 1;
			while (open < tokens.length && tokens[open].type != LEFT_BRACE)
				open++;

			final close:Int = findBlockEnd(tokens, open + 1);

			for (j in open + 1...close)
			{
				if (tokens[j].type == IDENTIFIER) members.set(j, true);
			}
		}

		return members;
	}

	function isTypeToken(token:Token):Bool
	{
		return switch (token.type)
		{
			case FLOAT, INT, BOOL, VEC2, VEC3, VEC4, BVEC2, BVEC3, BVEC4, IVEC2, IVEC3, IVEC4, MAT2, MAT3, MAT4, SAMPLER2D, SAMPLERCUBE, TYPE_NAME: true;
			default: false;
		}
	}

	function findFunctionEnd(tokens:Array<Token>, start:Int):Int
	{
		var depth:Int = 0;

		for (i in start...tokens.length)
		{
			switch (tokens[i].type)
			{
				case SEMICOLON if (depth == 0):
					return i;
				case LEFT_BRACE:
					depth++;
				case RIGHT_BRACE:
					depth--;
					if (depth == 0) return i + 1;
				default:
			}
		}

		return tokens.length;
	}

	function findBlockEnd(tokens:Array<Token>, start:Int):Int
	{
		var depth:Int = 0;

		for (i in start...tokens.length)
		{
			switch (tokens[i].type)
			{
				case LEFT_BRACE:
					depth++;
				case RIGHT_BRACE:
					if (depth == 0) return i;
					depth--;
				default:
			}
		}

		return tokens.length;
	}

	function remapUniforms(declaration:Declaration):String
	{
		for (name in declaration.names)
			uniformRemaps.push(remapUniform(name, declaration.type));

		return '';
	}

	function remapUniform(name:String, type:String):String
	{
		if (PASSTHROUGH_UNIFORMS.contains(type)) return 'uniform $type $name;';

		if (type == "sampler2D")
		{
			samplersIDs.set(name, samplerCount);
			return 'SAMPLER2D($name, ${samplerCount++});';
		}

		final internal:String = '${name}_internal';
		final unpacked:String = unpackUniform(internal, type);

		if (unpacked == null) return 'uniform $type $name;';

		mappedUniforms.set(name, type);

		// The uniform is reached through a macro, and the preprocessor does not know a variable
		// from a field: with `uniform vec3 r;` a plain `#define r ...` would also rewrite the
		// swizzle in `color.r`. Such a uniform gets a macro under another name instead, and its
		// uses are renamed to match (`renameAliasedUniforms`).
		var macroName:String = name;

		if (fieldNames.contains(name))
		{
			macroName = uniformAlias(name);
			aliasedUniforms.set(name, macroName);
		}

		return 'uniform vec4 $internal;\n#define $macroName $unpacked';
	}

	inline function uniformAlias(name:String):String
	{
		return '${name}_uniform';
	}

	function findFieldNames(source:String):Array<String>
	{
		final names:Array<String> = [];

		for (token in tokenize(source))
		{
			if (token.type == FIELD_SELECTION && !names.contains(token.data)) names.push(token.data);
		}

		return names;
	}

	function renameAliasedUniforms(source:String):String
	{
		if (!aliasedUniforms.keys().hasNext()) return source;

		final tokens:Array<Token> = tokenize(source);
		final members:Map<Int, Bool> = findStructMembers(tokens);
		final edits:Array<SourceEdit> = [];

		for (i in 0...tokens.length)
		{
			final token:Token = tokens[i];

			if (token.type != IDENTIFIER || !aliasedUniforms.exists(token.data) || members.exists(i)) continue;

			edits.push({start: tokenStart(token), end: tokenEnd(token), text: uniformAlias(token.data)});
		}

		return applyEdits(source, edits);
	}

	function unpackUniform(internal:String, type:String):String
	{
		return switch (type)
		{
			case "bool": '($internal.x != 0.0)';
			case "bvec2": 'bvec2($internal.x != 0.0, $internal.y != 0.0)';
			case "bvec3": 'bvec3($internal.x != 0.0, $internal.y != 0.0, $internal.z != 0.0)';
			case "bvec4": 'bvec4($internal.x != 0.0, $internal.y != 0.0, $internal.z != 0.0, $internal.w != 0.0)';
			case "float": '$internal.x';
			case "vec2": '$internal.xy';
			case "vec3": '$internal.xyz';
			case "int": 'int($internal.x)';
			case "ivec2": 'ivec2(int($internal.x), int($internal.y))';
			case "ivec3": 'ivec3(int($internal.x), int($internal.y), int($internal.z))';
			case "ivec4": 'ivec4(int($internal.x), int($internal.y), int($internal.z), int($internal.w))';
			case "mat2": 'mtxFromCols($internal.xy, $internal.zw)';
			default: null;
		}
	}

	function remapAttributes(declaration:Declaration):String
	{
		var results:String = '';

		for (name in declaration.names)
			results += remapAttribute(name, declaration.type);

		return results;
	}

	function remapAttribute(name:String, type:String):String
	{
		final role:Null<DeclarationRole> = roles[name];

		if (role == null) return 'uniform $type $name;';

		final bgfxName:Null<String> = getAttribBGFXName(name);
		if (bgfxName == null) return 'uniform $type $name;';

		inputs.push(bgfxName);

		if (role == Attribute) return '#define $name $bgfxName';

		var results:String = '';
		var selector:String;

		if (role == DualAttribute)
		{
			if (!sharedUseArrayEmitted)
			{
				results += 'uniform vec4 openfl_UseArray;\n';
				sharedUseArrayEmitted = true;
			}

			selector = 'openfl_UseArray.${ATTRIBUTE_FIELD[name]}';
		}
		else
		{
			results += 'uniform vec4 ${name}_useArray;\n';
			selector = '${name}_useArray.x';
		}

		final fallback:String = type == "float" ? '${name}_internal.x' : '${name}_internal';

		results += 'uniform vec4 ${name}_internal;\n';
		results += '#define $name ($selector != 0.0 ? $bgfxName : $fallback)';

		return results;
	}

	function remapVaryings(declaration:Declaration, isVertex:Bool):String
	{
		for (name in declaration.names)
		{
			if (roles[name] != Varying) continue;

			if (isVertex) outputs.push(name);
			else
			{
				inputs.push(name);
				fragmentVaryings.push({name: name, type: declaration.type});
			}
		}

		return '';
	}

	function rewriteMethodsCalls(source:String):String
	{
		final tokens:Array<Token> = tokenize(source);
		final edits:Array<SourceEdit> = [];

		var i:Int = 0;

		while (i < tokens.length)
		{
			if (i + 1 >= tokens.length || !isCallable(tokens[i]) || tokens[i + 1].type != LEFT_PAREN)
			{
				i++;
				continue;
			}

			final close:Int = findClosing(tokens, i + 1);
			if (close == -1)
			{
				i++;
				continue;
			}

			final name:Null<String> = rewriteCall(tokens[i].data, countArguments(tokens, i + 1, close));

			// A BC4 bitmap holds one channel: openfl_expand gives its color back
			if ((name ?? tokens[i].data) == "texture2D" && tokens[i + 2].data == "bitmap")
			{
				edits.push({start: tokenStart(tokens[i]), end: tokenEnd(tokens[i]), text: "openfl_expand(texture2D"});
				edits.push({start: tokenStart(tokens[close]), end: tokenEnd(tokens[close]), text: "))"});
			}
			else if (name != null)
			{
				final text:String = name;
				edits.push({start: tokenStart(tokens[i]), end: tokenEnd(tokens[i]), text: text});
			}

			i++;
		}

		return applyEdits(source, edits);
	}

	function rewriteCall(name:String, arguments:Int):Null<String>
	{
		if (name == "atan") return arguments == 2 ? "atan2" : null;

		// GLSL 1.30's texture() is not in bgfx_shader.sh, unless the shader defines it itself
		if (name == "texture" && !definesTexture) return arguments == 2 ? "texture2D" : arguments == 3 ? "texture2DBias" : null;

		if (MATRIX_SIZES.exists(name))
		{
			final size:Int = MATRIX_SIZES[name] ?? 0;

			if (arguments != 1 && arguments != size && arguments != size * size) return null;

			constructorHelpers.set(name, true);
			return 'openfl_$name';
		}

		if (arguments != 1) return null;

		if (UVECTOR_SIZES.exists(name)) return '${name}_splat';

		if (VECTOR_SIZES.exists(name))
		{
			constructorHelpers.set(name, true);
			return 'openfl_$name';
		}

		return null;
	}

	// HLSL only swizzles with xyzw and rgba, not GLSL's texture coordinate letters stpq
	function rewriteSwizzles(source:String):String
	{
		final tokens:Array<Token> = tokenize(source);
		final members:Map<Int, Bool> = findStructMembers(tokens);
		final memberNames:Map<String, Bool> = [for (i in members.keys()) tokens[i].data => true];
		final edits:Array<SourceEdit> = [];
		final swizzle:EReg = ~/^[stpq]{1,4}$/;

		for (token in tokens)
		{
			if (token.type != FIELD_SELECTION || !swizzle.match(token.data) || memberNames.exists(token.data)) continue;

			final text:String = [for (i in 0...token.data.length) "xyzw".charAt("stpq".indexOf(token.data.charAt(i)))].join("");
			edits.push({start: tokenStart(token), end: tokenEnd(token), text: text});
		}

		return applyEdits(source, edits);
	}

	// GLSL builds a struct by calling its name, HLSL has no such constructor, so every struct gets a function that builds it
	function rewriteStructConstructors(source:String):String
	{
		final tokens:Array<Token> = tokenize(source);
		final edits:Array<SourceEdit> = [];
		final structs:Map<String, Bool> = new Map<String, Bool>();

		for (i in 0...tokens.length - 1)
		{
			if (tokens[i].type != STRUCT) continue;

			final name:String = tokens[i + 1].data;

			var open:Int = i + 1;
			while (open < tokens.length && tokens[open].type != LEFT_BRACE)
				open++;

			final close:Int = findBlockEnd(tokens, open + 1);
			if (close >= tokens.length - 1 || tokens[close + 1].type != SEMICOLON) continue;

			final params:Array<String> = [];
			final fields:Array<String> = [];
			var type:Null<String> = null;
			var j:Int = open + 1;

			while (j < close)
			{
				final token:Token = tokens[j];

				switch (token.type)
				{
					case SEMICOLON:
						type = null;
					case COMMA, CONST, HIGH_PRECISION, MEDIUM_PRECISION, LOW_PRECISION:
					case IDENTIFIER if (type != null):
						var array:String = "";
						if (j + 1 < close && tokens[j + 1].type == LEFT_BRACKET)
						{
							final end:Int = findInitializerEnd(tokens, j + 2);
							array = sourceRange(source, tokens, j + 1, end);
							j = end;
						}
						params.push('$type _${params.length}$array');
						fields.push('_s.${token.data} = _${fields.length};');
					default:
						if (type == null) type = token.data;
				}

				j++;
			}

			if (params.length == 0) continue;

			structs.set(name, true);
			edits.push({
				start: tokenEnd(tokens[close + 1]),
				end: tokenEnd(tokens[close + 1]),
				text: '\n$name openfl_$name(${params.join(", ")}) { $name _s; ${fields.join(" ")} return _s; }'
			});
		}

		for (i in 0...tokens.length - 1)
		{
			if (structs.exists(tokens[i].data) && tokens[i + 1].type == LEFT_PAREN && (i == 0 || tokens[i - 1].type != STRUCT))
				edits.push({start: tokenStart(tokens[i]), end: tokenEnd(tokens[i]), text: 'openfl_${tokens[i].data}'});
		}

		return applyEdits(source, edits);
	}

	// GLSL multiplies vectors and matrices with `*`, HLSL needs mul(), which bgfx gives every backend
	function rewriteMatrixProducts(source:String):String
	{
		var tokens:Array<Token> = tokenize(source);
		final matrices:Map<String, Bool> = new Map<String, Bool>();
		final matrixFunctions:Map<String, Bool> = new Map<String, Bool>();

		for (i in 0...tokens.length - 1)
		{
			switch (tokens[i].type)
			{
				case MAT2, MAT3, MAT4 if (tokens[i + 1].type == IDENTIFIER):
					if (i + 2 < tokens.length && tokens[i + 2].type == LEFT_PAREN) matrixFunctions.set(tokens[i + 1].data, true);
					else matrices.set(tokens[i + 1].data, true);
				default:
			}
		}

		var rewritten:Bool = true;

		while (rewritten)
		{
			rewritten = false;

			for (i in 1...tokens.length - 1)
			{
				final type:TokenType = tokens[i].type;
				if (type != STAR && type != MUL_ASSIGN) continue;

				final left:Int = primaryStart(tokens, i - 1);
				if (left == -1) continue;

				if (type == MUL_ASSIGN)
				{
					final rightEnd:Int = findInitializerEnd(tokens, i + 1) - 1;
					if (rightEnd <= i || !isMatrixExpression(tokens, i + 1, rightEnd, matrices, matrixFunctions)) continue;

					final target:String = sourceRange(source, tokens, left, i - 1);
					source = replaceRange(source, tokens, left, rightEnd, '$target = mul($target, ${sourceRange(source, tokens, i + 1, rightEnd)})');
				}
				else
				{
					final rightEnd:Int = primaryEnd(tokens, i + 1);
					if (rightEnd == -1) continue;

					if (!isMatrixExpression(tokens, left, i - 1, matrices, matrixFunctions)
						&& !isMatrixExpression(tokens, i + 1, rightEnd, matrices, matrixFunctions)) continue;

					// `*` and `/` group from the left, so the whole chain before this `*` is its left operand
					var start:Int = left;
					while (start > 1 && (tokens[start - 1].type == STAR || tokens[start - 1].type == SLASH))
					{
						final previous:Int = primaryStart(tokens, start - 2);
						if (previous == -1) break;
						start = previous;
					}

					source = replaceRange(source, tokens, start, rightEnd,
						'mul(${sourceRange(source, tokens, start, i - 1)}, ${sourceRange(source, tokens, i + 1, rightEnd)})');
				}

				tokens = tokenize(source);
				rewritten = true;
				break;
			}
		}

		return source;
	}

	// GLSL's `==` and `!=` compare whole vectors and give one bool, HLSL's compare each component and give a bool vector
	function rewriteVectorComparisons(source:String):String
	{
		var tokens:Array<Token> = tokenize(source);
		var rewritten:Bool = true;

		while (rewritten)
		{
			rewritten = false;

			for (i in 1...tokens.length - 1)
			{
				final type:TokenType = tokens[i].type;
				if (type != EQ_OP && type != NE_OP) continue;

				final left:Int = operandStart(tokens, i - 1);
				final right:Int = operandEnd(tokens, i + 1);
				if (left > i - 1 || right < i + 1) continue;

				if (!isVectorExpression(tokens, left, i - 1, i) && !isVectorExpression(tokens, i + 1, right, i)) continue;

				final a:String = sourceRange(source, tokens, left, i - 1);
				final b:String = sourceRange(source, tokens, i + 1, right);
				source = replaceRange(source, tokens, left, right, type == EQ_OP ? 'all(equal($a, $b))' : 'any(notEqual($a, $b))');

				tokens = tokenize(source);
				rewritten = true;
				break;
			}
		}

		return source;
	}

	// Whether `name` is declared as a vector by its last declaration before `at`, which a declaration in an
	// earlier function can be, as no scopes are tracked; `function` looks for a function's declaration instead
	function isDeclaredVector(tokens:Array<Token>, name:String, at:Int, isFunction:Bool):Bool
	{
		var i:Int = at - 1;

		while (i > 0)
		{
			if (tokens[i].type == IDENTIFIER && tokens[i].data == name)
			{
				if (isTypeToken(tokens[i - 1]))
				{
					final declaresFunction:Bool = i + 1 < tokens.length && tokens[i + 1].type == LEFT_PAREN;
					if (declaresFunction == isFunction) return isVectorType(tokens[i - 1].type);
				}
				else if (!isFunction && tokens[i - 1].type == COMMA)
				{
					// One of several declared together, `float a = 0.0, b = 1.0;`, which take the type the statement starts with
					final type:Null<TokenType> = listDeclarationType(tokens, i - 1);
					if (type != null) return isVectorType(type);
				}
			}

			i--;
		}

		return false;
	}

	inline function isVectorType(type:TokenType):Bool
	{
		return switch (type)
		{
			case VEC2, VEC3, VEC4, BVEC2, BVEC3, BVEC4, IVEC2, IVEC3, IVEC4: true;
			default: false;
		}
	}

	// Whether a token ends the operand of a comparison: anything that binds looser than `==`, or a bracket it sits in
	inline function endsComparisonOperand(type:TokenType):Bool
	{
		return switch (type)
		{
			case COMMA, SEMICOLON, LEFT_BRACE, RIGHT_BRACE, AND_OP, OR_OP, XOR_OP, QUESTION, COLON, EQ_OP, NE_OP, EQUAL, MUL_ASSIGN, DIV_ASSIGN,
				ADD_ASSIGN, MOD_ASSIGN, SUB_ASSIGN, LEFT_ASSIGN, RIGHT_ASSIGN, AND_ASSIGN, XOR_ASSIGN, OR_ASSIGN, RETURN, AMPERSAND, CARET, VERTICAL_BAR:
				true;
			default: false;
		}
	}

	function operandStart(tokens:Array<Token>, end:Int):Int
	{
		var depth:Int = 0;
		var i:Int = end;

		while (i >= 0)
		{
			switch (tokens[i].type)
			{
				case RIGHT_PAREN, RIGHT_BRACKET:
					depth++;
				case LEFT_PAREN, LEFT_BRACKET:
					if (depth == 0) return i + 1;
					depth--;
				case type if (depth == 0 && endsComparisonOperand(type)):
					return i + 1;
				default:
			}

			i--;
		}

		return 0;
	}

	function operandEnd(tokens:Array<Token>, start:Int):Int
	{
		var depth:Int = 0;
		var i:Int = start;

		while (i < tokens.length)
		{
			switch (tokens[i].type)
			{
				case LEFT_PAREN, LEFT_BRACKET:
					depth++;
				case RIGHT_PAREN, RIGHT_BRACKET:
					if (depth == 0) return i - 1;
					depth--;
				case type if (depth == 0 && endsComparisonOperand(type)):
					return i - 1;
				default:
			}

			i++;
		}

		return tokens.length - 1;
	}

	// Whether an expression gives a vector: a vector variable or a swizzle of more than one component, a constructor, a texture
	// sample, a function declared to return one, or a built-in that keeps the type of a vector it is given
	function isVectorExpression(tokens:Array<Token>, start:Int, end:Int, at:Int):Bool
	{
		var i:Int = start;

		while (i <= end)
		{
			final token:Token = tokens[i];
			final call:Bool = isCallable(token) && i + 1 <= end && tokens[i + 1].type == LEFT_PAREN;

			if (call)
			{
				final close:Int = findClosing(tokens, i + 1);
				if (close == -1 || close > end) return false;

				// A swizzle after it decides what it gives
				final swizzle:Int = swizzleLength(tokens, close, end);
				if (swizzle > 0)
				{
					if (swizzle > 1) return true;
					i = close + 3;
					continue;
				}

				if (isVectorType(token.type)) return true;

				switch (token.data)
				{
					case "texture2D", "texture2DLod", "texture2DBias", "texture2DProj", "texture", "textureCube", "flixel_texture2D", "openfl_expand":
						return true;
					case "abs", "sign", "floor", "ceil", "fract", "mod", "min", "max", "clamp", "mix", "step", "smoothstep", "pow", "exp", "log",
						"exp2", "log2", "sqrt", "inversesqrt", "sin", "cos", "tan", "asin", "acos", "atan", "radians", "degrees", "normalize",
						"reflect", "refract", "faceforward":
						if (isVectorExpression(tokens, i + 2, close - 1, at)) return true;
					default:
						if (isDeclaredVector(tokens, token.data, at, true)) return true;
				}

				i = close + 1;
			}
			else if (token.type == LEFT_PAREN)
			{
				final close:Int = findClosing(tokens, i);
				if (close == -1 || close > end) return false;

				final swizzle:Int = swizzleLength(tokens, close, end);
				if (swizzle > 0)
				{
					if (swizzle > 1) return true;
					i = close + 3;
					continue;
				}

				if (isVectorExpression(tokens, i + 1, close - 1, at)) return true;
				i = close + 1;
			}
			else if (token.type == IDENTIFIER)
			{
				if (i + 2 <= end && tokens[i + 1].type == DOT)
				{
					if (~/^([xyzw]{2,4}|[rgba]{2,4}|[stpq]{2,4})$/.match(tokens[i + 2].data)) return true;
					i += 3;
				}
				else if (i + 1 <= end && tokens[i + 1].type == LEFT_BRACKET)
				{
					i += 2;
				}
				else
				{
					if (isDeclaredVector(tokens, token.data, at, false)) return true;
					i++;
				}
			}
			else
			{
				i++;
			}
		}

		return false;
	}

	// The type of a declaration list that `comma` is in, or null when it is in no declaration
	function listDeclarationType(tokens:Array<Token>, comma:Int):Null<TokenType>
	{
		var depth:Int = 0;
		var i:Int = comma - 1;

		while (i >= 0)
		{
			switch (tokens[i].type)
			{
				case RIGHT_PAREN, RIGHT_BRACKET:
					depth++;
				case LEFT_PAREN, LEFT_BRACKET:
					if (depth == 0) return null;
					depth--;
				case SEMICOLON, LEFT_BRACE, RIGHT_BRACE if (depth == 0):
					break;
				default:
			}

			i--;
		}

		var start:Int = i + 1;
		while (start < comma && (isQualifier(tokens[start].type) || tokens[start].type == CONST || tokens[start].type == HIGH_PRECISION
			|| tokens[start].type == MEDIUM_PRECISION || tokens[start].type == LOW_PRECISION))
			start++;

		return start < comma && isTypeToken(tokens[start]) && tokens[start + 1].type == IDENTIFIER ? tokens[start].type : null;
	}

	// The number of components a swizzle right after `close` picks, or 0 when there is none
	function swizzleLength(tokens:Array<Token>, close:Int, end:Int):Int
	{
		if (close + 2 > end || tokens[close + 1].type != DOT) return 0;

		final field:String = tokens[close + 2].data;
		return ~/^([xyzw]{1,4}|[rgba]{1,4}|[stpq]{1,4})$/.match(field) ? field.length : 0;
	}

	function isMatrixExpression(tokens:Array<Token>, start:Int, end:Int, matrices:Map<String, Bool>, matrixFunctions:Map<String, Bool>):Bool
	{
		while (start < end && (tokens[start].type == DASH || tokens[start].type == PLUS))
			start++;

		final token:Token = tokens[start];

		if (start == end) return token.type == IDENTIFIER && matrices.exists(token.data);

		if (token.type == LEFT_PAREN && findClosing(tokens, start) == end)
		{
			return primaryEnd(tokens, start + 1) == end - 1 && isMatrixExpression(tokens, start + 1, end - 1, matrices, matrixFunctions);
		}

		if (!isCallable(token) || tokens[start + 1].type != LEFT_PAREN || findClosing(tokens, start + 1) != end) return false;

		return switch (token.data)
		{
			case "mat2", "mat3", "mat4", "openfl_mat2", "openfl_mat3", "openfl_mat4", "mtxFromCols", "transpose": true;
			case "mul":
				final comma:Int = findArgumentSeparator(tokens, start + 1, end);
				if (comma == -1) return false;
				final a:Bool = isMatrixExpression(tokens, start + 2, comma - 1, matrices, matrixFunctions);
				final b:Bool = isMatrixExpression(tokens, comma + 1, end - 1, matrices, matrixFunctions);
				(a && b) || (a && isScalarLiteral(tokens, comma + 1, end - 1)) || (b && isScalarLiteral(tokens, start + 2, comma - 1));
			default: matrixFunctions.exists(token.data);
		}
	}

	function isScalarLiteral(tokens:Array<Token>, start:Int, end:Int):Bool
	{
		return start == end && (tokens[start].type == FLOATCONSTANT || tokens[start].type == INTCONSTANT);
	}

	function findArgumentSeparator(tokens:Array<Token>, open:Int, close:Int):Int
	{
		var depth:Int = 0;

		for (i in open + 1...close)
		{
			switch (tokens[i].type)
			{
				case LEFT_PAREN, LEFT_BRACKET:
					depth++;
				case RIGHT_PAREN, RIGHT_BRACKET:
					depth--;
				case COMMA if (depth == 0):
					return i;
				default:
			}
		}

		return -1;
	}

	// The first token of the operand that ends at `end`: a name, a constant, a call or a parenthesis, with its fields and indices
	function primaryStart(tokens:Array<Token>, end:Int):Int
	{
		var i:Int = end;

		while (i >= 0)
		{
			var base:Int = switch (tokens[i].type)
			{
				case IDENTIFIER, FIELD_SELECTION, INTCONSTANT, FLOATCONSTANT, BOOLCONSTANT: i;
				case RIGHT_PAREN | RIGHT_BRACKET:
					final open:Int = findOpening(tokens, i);
					if (open == -1) return -1;
					if (tokens[i].type == RIGHT_BRACKET)
					{
						i = open - 1;
						continue;
					}
					open > 0 && isCallable(tokens[open - 1]) ? open - 1 : open;
				default: -1;
			}

			if (base == -1) return -1;
			if (base < 2 || tokens[base - 1].type != DOT) return base;

			i = base - 2;
		}

		return -1;
	}

	// The last token of the operand that starts at `start`, see primaryStart
	function primaryEnd(tokens:Array<Token>, start:Int):Int
	{
		var i:Int = start;

		while (i < tokens.length && (tokens[i].type == DASH || tokens[i].type == PLUS))
			i++;

		if (i >= tokens.length) return -1;

		if (tokens[i].type == LEFT_PAREN || (isCallable(tokens[i]) && i + 1 < tokens.length && tokens[i + 1].type == LEFT_PAREN))
		{
			i = findClosing(tokens, tokens[i].type == LEFT_PAREN ? i : i + 1);
			if (i == -1) return -1;
		}
		else
		{
			switch (tokens[i].type)
			{
				case IDENTIFIER, INTCONSTANT, FLOATCONSTANT, BOOLCONSTANT:
				default: return -1;
			}
		}

		while (i + 1 < tokens.length)
		{
			switch (tokens[i + 1].type)
			{
				case LEFT_BRACKET:
					final close:Int = findInitializerEnd(tokens, i + 2);
					if (close >= tokens.length || tokens[close].type != RIGHT_BRACKET) return -1;
					i = close;
				case DOT if (i + 2 < tokens.length):
					i += 2;
				default:
					break;
			}
		}

		return i;
	}

	function findOpening(tokens:Array<Token>, close:Int):Int
	{
		var depth:Int = 0;
		var i:Int = close;

		while (i >= 0)
		{
			switch (tokens[i].type)
			{
				case RIGHT_PAREN, RIGHT_BRACKET:
					depth++;
				case LEFT_PAREN, LEFT_BRACKET:
					depth--;
					if (depth == 0) return i;
				default:
			}

			i--;
		}

		return -1;
	}

	inline function sourceRange(source:String, tokens:Array<Token>, start:Int, end:Int):String
	{
		return source.substring(tokenStart(tokens[start]), tokenEnd(tokens[end]));
	}

	inline function replaceRange(source:String, tokens:Array<Token>, start:Int, end:Int, text:String):String
	{
		return source.substring(0, tokenStart(tokens[start])) + text + source.substring(tokenEnd(tokens[end]));
	}

	function countArguments(tokens:Array<Token>, open:Int, close:Int):Int
	{
		if (close <= open + 1) return 0;

		var count:Int = 1;
		var depth:Int = 0;

		for (i in open + 1...close)
		{
			switch (tokens[i].type)
			{
				case LEFT_PAREN, LEFT_BRACKET, LEFT_BRACE:
					depth++;
				case RIGHT_PAREN, RIGHT_BRACKET, RIGHT_BRACE:
					depth--;
				case COMMA if (depth == 0):
					count++;
				default:
			}
		}

		return count;
	}

	function constructorHelperDefs():String
	{
		var results:String = '';

		for (name in constructorHelpers.keys())
		{
			if (VECTOR_SIZES.exists(name)) results += vectorConstructorHelper(name);
			else
				results += matrixConstructorHelper(name);
		}

		return results;
	}

	function vectorConstructorHelper(name:String):String
	{
		final size:Int = VECTOR_SIZES[name] ?? 0;
		final swizzle:String = ".xyzw".substr(0, size + 1);

		var results:String = '$name openfl_$name(float v) { return ${name}_splat(v); }
' + '$name openfl_$name(int v) { return ${name}_splat(float(v)); }
';

		for (source in size...5)
			results += '$name openfl_$name(vec$source v) { return ${source == size ? "v" : 'v$swizzle'}; }\n';

		results += '$name openfl_$name(bvec$size v) { return $name(v); }\n';
		results += '$name openfl_$name(ivec$size v) { return $name(v); }\n';

		return results;
	}

	function matrixConstructorHelper(name:String):String
	{
		final size:Int = MATRIX_SIZES[name] ?? 0;
		final vector:String = 'vec$size';
		final diagonal:Array<String> = [];

		for (row in 0...size)
		{
			for (column in 0...size)
				diagonal.push(row == column ? "v" : "0.0");
		}

		var results:String = '';

		results += '$name openfl_$name(float v) { return $name(${diagonal.join(", ")}); }\n'
			+ '$name openfl_$name(int v) { return openfl_$name(float(v)); }\n'
			+ '$name openfl_$name($name v) { return v; }\n';

		final columns:Array<String> = [for (i in 0...size) 'c$i'];
		final columnArgs:Array<String> = [for (c in columns) '$vector $c'];

		results += '$name openfl_$name(${columnArgs.join(", ")}) { return mtxFromCols(${columns.join(", ")}); }\n';

		final scalarArgs:Array<String> = [];
		final scalarColumns:Array<String> = [];

		for (column in 0...size)
		{
			final parts:Array<String> = [];

			for (row in 0...size)
			{
				final arg:String = 'm$column$row';
				scalarArgs.push('float $arg');
				parts.push(arg);
			}

			scalarColumns.push('$vector(${parts.join(", ")})');
		}

		results += '$name openfl_$name(${scalarArgs.join(", ")}) { return mtxFromCols(${scalarColumns.join(", ")}); }\n';

		return results;
	}

	function normalize(source:String):String
	{
		source = source.split("\r\n").join("\n");
		source = VOID_MAIN.replace(source, "void main()");

		return source;
	}

	function collapseBlankLines(source:String):String
	{
		while (BLANK_LINES.match(source))
			source = BLANK_LINES.replace(source, "\n");

		return source;
	}

	function checkMacroRedefinitions(source:String):String
	{
		final edits:Array<SourceEdit> = [];

		for (token in tokenize(source))
		{
			if (token.type != PREPROCESSOR_DIRECTIVE) continue;

			final name:Null<String> = definedMacroName(token.data);
			if (name == null) continue;

			final start:Int = tokenStart(token);
			edits.push({start: start, end: start, text: '#undef $name\n'});
		}

		return applyEdits(source, edits);
	}

	function definedMacroName(directive:String):Null<String>
	{
		return MACRO_DEFINE.match(directive) ? MACRO_DEFINE.matched(1) : null;
	}

	function fixConstInitializers(source:String):String
	{
		final tokens:Array<Token> = tokenize(source);
		final edits:Array<SourceEdit> = [];

		var depth:Int = 0;

		for (i in 0...tokens.length)
		{
			final token:Token = tokens[i];

			switch (token.type)
			{
				case LEFT_BRACE:
					depth++;
				case RIGHT_BRACE:
					depth--;

				case CONST if (depth > 0):
					if (checkConstInitializer(tokens, i)) edits.push({start: tokenStart(token), end: tokenEnd(token), text: ""});

				default:
			}
		}

		return applyEdits(source, edits);
	}

	function checkConstInitializer(tokens:Array<Token>, start:Int):Bool
	{
		for (i in start + 1...tokens.length)
		{
			final token:Token = tokens[i];

			if (token.type == SEMICOLON || token.type == RIGHT_BRACE) return false;

			if (token.type != IDENTIFIER || !token.data.startsWith("openfl_")) continue;
			if (i + 1 < tokens.length && tokens[i + 1].type == LEFT_PAREN) return true;
		}

		return false;
	}

	function applyGlobalQualifiers(source:String):String
	{
		final tokens:Array<Token> = tokenize(source);
		final edits:Array<SourceEdit> = [];

		var depth:Int = 0;
		var parens:Int = 0;
		var statementStart:Bool = true;

		for (i in 0...tokens.length)
		{
			final token:Token = tokens[i];

			if (statementStart && depth == 0 && parens == 0 && isGlobalVariable(tokens, i))
			{
				usedGlobalMacro = true;
				edits.push({start: tokenStart(token), end: tokenStart(token), text: "OPENFL_G "});
			}

			statementStart = false;

			switch (token.type)
			{
				case LEFT_BRACE:
					depth++;
				case RIGHT_BRACE:
					depth--;
					statementStart = depth == 0;
				case LEFT_PAREN:
					parens++;
				case RIGHT_PAREN:
					parens--;
				case SEMICOLON, PREPROCESSOR_DIRECTIVE:
					statementStart = depth == 0 && parens == 0;

				case CONST if (depth == 0 && parens == 0):
					usedConstMacro = true;
					edits.push({start: tokenStart(token), end: tokenEnd(token), text: "OPENFL_CONST"});

				default:
			}
		}

		return applyEdits(source, edits);
	}

	function isGlobalVariable(tokens:Array<Token>, start:Int):Bool
	{
		var i:Int = start;

		while (i < tokens.length
			&& (tokens[i].type == HIGH_PRECISION || tokens[i].type == MEDIUM_PRECISION || tokens[i].type == LOW_PRECISION))
			i++;

		if (i + 2 >= tokens.length) return false;

		switch (tokens[i].type)
		{
			case UNIFORM, VARYING, ATTRIBUTE, CONST, IN, OUT, INOUT, INVARIANT, PRECISION, STRUCT, PREPROCESSOR_DIRECTIVE, SEMICOLON:
				return false;
			default:
		}

		if (tokens[i + 1].type != IDENTIFIER) return false;

		return switch (tokens[i + 2].type)
		{
			case EQUAL, SEMICOLON, COMMA, LEFT_BRACKET: true;
			default: false;
		}
	}

	function promoteFragmentVaryings(source:String):String
	{
		if (fragmentVaryings.length == 0 || source.indexOf("void main()") == -1) return source;

		usedGlobalMacro = true;

		var globals:String = '';
		var copies:String = '';

		for (varying in fragmentVaryings)
		{
			source = new EReg('\\b${varying.name}\\b', 'g').replace(source, '${varying.name}_g');
			globals += 'OPENFL_G ${varying.type} ${varying.name}_g;\n';
			copies += '${varying.name}_g = ${varying.name};\n';
		}

		source = new EReg('void\\s+main\\s*\\(\\s*\\)\\s*\\{', '').replace(source, 'void main() {\n' + copies);

		return globals + source;
	}

	function promoteFragmentCoord(source:String):String
	{
		if (source.indexOf("gl_FragCoord") == -1 || source.indexOf("void main()") == -1) return source;

		usedGlobalMacro = true;

		source = new EReg('\\bgl_FragCoord\\b', 'g').replace(source, 'openfl_FragCoord_g');
		source = new EReg('void\\s+main\\s*\\(\\s*\\)\\s*\\{', '').replace(source, 'void main() {\nopenfl_FragCoord_g = gl_FragCoord;\n');

		return 'OPENFL_G vec4 openfl_FragCoord_g;\n' + source;
	}

	function buildHeader(source:String):String
	{
		inputs.sort(Reflect.compare);
		outputs.sort(Reflect.compare);

		var header:String = '';

		if (inputs.length > 0) header += '$$input ${inputs.join(", ")}\n';

		if (outputs.length > 0) header += '$$output ${outputs.join(", ")}\n';

		if (source.indexOf("bgfx_shader.sh") == -1) header += '#include "bgfx_shader.sh"\n';

		for (declaration in uniformRemaps)
			header += declaration + "\n";

		if (usedConstMacro) header += '#if BGFX_SHADER_LANGUAGE_HLSL\n#define OPENFL_CONST static const\n#else\n#define OPENFL_CONST const\n#endif\n';

		if (usedGlobalMacro)
			header += '#if BGFX_SHADER_LANGUAGE_HLSL || BGFX_SHADER_LANGUAGE_PSSL || BGFX_SHADER_LANGUAGE_SPIRV || BGFX_SHADER_LANGUAGE_WGSL || BGFX_SHADER_LANGUAGE_METAL\n#define OPENFL_G static\n#else\n#define OPENFL_G\n#endif\n';

		header += constructorHelperDefs();

		// Both uniforms are zero for a texture with its own colors
		if (source.indexOf("openfl_expand(") != -1)
			header += 'uniform vec4 openfl_ChannelScale;\nuniform vec4 openfl_ChannelAdd;\n'
				+ 'vec4 openfl_expand(vec4 c) { return mix(c, c.rrrr * openfl_ChannelScale + openfl_ChannelAdd, '
				+ 'step(0.5, openfl_ChannelScale.a + openfl_ChannelAdd.a)); }\n';

		return header;
	}

	function tokenize(source:String):Array<Token>
	{
		// re-use the token if it is unchanged
		if (tokenizedSource != source)
		{
			tokenizedTokens = GLSLTokenizer.tokenize(source, null, null, true);
			tokenizedSource = source;
		}

		return tokenizedTokens;
	}

	function clearTokens():Void
	{
		tokenizedSource = null;
		tokenizedTokens = [];
	}

	inline function tokenStart(token:Token):Int
	{
		return token.position;
	}

	inline function tokenEnd(token:Token):Int
	{
		return tokenStart(token) + token.data.length;
	}

	function isCallable(token:Token):Bool
	{
		return switch (token.type)
		{
			case IDENTIFIER, VEC2, VEC3, VEC4, MAT2, MAT3, MAT4, BVEC2, BVEC3, BVEC4, IVEC2, IVEC3, IVEC4: true;
			default: false;
		}
	}

	function findClosing(tokens:Array<Token>, open:Int):Int
	{
		var depth:Int = 0;

		for (i in open...tokens.length)
		{
			switch (tokens[i].type)
			{
				case LEFT_PAREN:
					depth++;
				case RIGHT_PAREN:
					depth--;
					if (depth == 0) return i;
				default:
			}
		}

		return -1;
	}

	function filterNames(role:DeclarationRole):Array<String>
	{
		final names:Array<String> = [for (name in roles.keys()) if (roles[name] == role) name];
		names.sort(Reflect.compare);

		return names;
	}

	function getAttribSemantic(name:String):Null<String>
	{
		final semantic:Null<String> = ATTRIBUTE_SEMANTICS[name];

		return semantic != null ? semantic : dynamicSemantics[name];
	}

	function getAttribBGFXName(name:String):Null<String>
	{
		final semantic:Null<String> = getAttribSemantic(name);

		return semantic == null ? null : 'a_${semantic.toLowerCase()}';
	}

	function defaultValue(type:String):String
	{
		return switch (type)
		{
			case "vec4": "vec4(0.0, 0.0, 0.0, 1.0)";
			case "vec3": "vec3(0.0, 0.0, 0.0)";
			case "vec2": "vec2(0.0, 0.0)";
			default: "0.0";
		}
	}

	function applyEdits(source:String, edits:Array<SourceEdit>):String
	{
		if (edits.length == 0) return source;

		edits.sort((a, b) -> a.start - b.start);

		final results:StringBuf = new StringBuf();
		var position:Int = 0;

		for (edit in edits)
		{
			if (edit.start < position) continue;

			results.addSub(source, position, edit.start - position);
			results.add(edit.text);
			position = edit.end;
		}

		results.addSub(source, position, source.length - position);

		return results.toString();
	}
}

enum DeclarationRole
{
	Attribute;
	DualAttribute;
	DynamicAttribute;
	Varying;
}

@:structInit
final class Declaration
{
	public var qualifier:TokenType;
	public var type:String;
	public var names:Array<String>;
	public var start:Int;
	public var end:Int;
}
