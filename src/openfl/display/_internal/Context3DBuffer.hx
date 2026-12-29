package openfl.display._internal;

import lime.utils.Float32Array;
import lime.utils.UInt16Array;
import openfl.display3D.Context3D;
import openfl.display3D.VertexBuffer3D;

@SuppressWarnings("checkstyle:FieldDocComment")
class Context3DBuffer
{
	@:noCompletion static inline var MAX_INDEX_BUFFER_LENGTH:Int = 0xFFFF;
	@:noCompletion private static inline var MAX_QUAD_INDEX_BUFFER_LENGTH:Int = 0xFFFC;

	public var dataPerVertex:Int;
	public var elementCount:Int;
	public var elementType:Context3DElementType;
	public var indexBufferData:Array<UInt16Array>;
	public var vertexBuffer:VertexBuffer3D;
	public var vertexBufferData:Float32Array;
	public var vertexCount:Int;

	@:noCompletion private var context3D:Context3D;

	public function new(context3D:Context3D, elementType:Context3DElementType, elementCount:Int, dataPerVertex:Int)
	{
		this.context3D = context3D;
		this.elementType = elementType;
		this.dataPerVertex = dataPerVertex;

		vertexCount = 0;

		resize(elementCount);
	}

	public function flushVertexBufferData():Void
	{
		if (vertexBufferData.length > vertexCount)
		{
			vertexCount = vertexBufferData.length;
			vertexBuffer = context3D.createVertexBuffer(vertexCount, dataPerVertex, DYNAMIC_DRAW);
		}

		var verticesPerElement = switch (elementType)
		{
			case QUADS: 4;
			case TRIANGLES, TRIANGLE_INDICES: 3;
			default: 0;
		}

		var usedBytes = elementCount * verticesPerElement * dataPerVertex * 4;
		if (verticesPerElement == 0 || usedBytes <= 0 || usedBytes > vertexBufferData.byteLength)
		{
			usedBytes = vertexBufferData.byteLength;
		}

		vertexBuffer.uploadFromTypedArray(vertexBufferData, usedBytes);
	}

	public function resize(elementCount:Int, dataPerVertex:Int = -1):Void
	{
		this.elementCount = elementCount;

		if (dataPerVertex == -1) dataPerVertex = this.dataPerVertex;

		if (dataPerVertex != this.dataPerVertex)
		{
			vertexBuffer = null;
			vertexCount = 0;

			this.dataPerVertex = dataPerVertex;
		}

		var numVertices = 0;

		switch (elementType)
		{
			case QUADS:
				numVertices = elementCount * 4;

			case TRIANGLES, TRIANGLE_INDICES:
				numVertices = elementCount * 3;

			default:
		}

		var vertexLength = numVertices * dataPerVertex;

		if (vertexBufferData == null)
		{
			vertexBufferData = new Float32Array(vertexLength);
		}
		else if (vertexLength > vertexBufferData.length)
		{
			var cacheBufferData = vertexBufferData;
			vertexBufferData = new Float32Array(vertexLength);
			vertexBufferData.set(cacheBufferData);
		}
	}
}

enum Context3DElementType
{
	QUADS;
	TRIANGLES;
	TRIANGLE_INDICES;
}
