Class Fitbit.Api.Client.requests.getDataPoints Extends Fitbit.Api.Client.requests.GenericRequest [ ProcedureBlock ]
{

Parameter METHOD = "get";

Parameter URL = "/dataTypes/{dataType}/dataPoints";

Property %Consume As %String(MAXLEN = "");

Property %ContentType As %String(MAXLEN = "");

Property %URL As %String(MAXLEN = "") [ InitialExpression = {..#URL} ];

/// pathDataType like weight
Property pathDataType As %String(MAXLEN = "");

/// pathId to get one specific record
Property pathId As %String(MAXLEN = "");

/// pageSize
Property pageSize As %Integer;

/// pageToken
Property pageToken As %String(MAXLEN = "");

/// doReconcile
Property doReconcile As %Boolean;

Method LoadHttpRequestObject(ByRef httpRequest As %Net.HttpRequest) As %Status
{
	Set sc = $$$OK
	Set httpRequest.ContentType = ..%ContentType
	Do httpRequest.SetHeader("accept", ..%Consume)

	set ..%URL = $REPLACE(..#URL, "{dataType}", ..pathDataType)
	
	if (..pathId '= "")
	{
		set ..%URL = ..%URL _ "/" _ ..pathId
	}
	elseif ..doReconcile
	{
		set ..%URL = ..%URL _ ":reconcile"
	}

	if (..pageSize '= "")
	{
		do httpRequest.SetParam("pageSize", ..pageSize)
	}

	if (..pageToken '= "")
	{
		do httpRequest.SetParam("pageToken", ..pageToken)
	}

	return sc
}

Storage Default
{
<Data name="getDataPointsDefaultData">
<Subscript>"getDataPoints"</Subscript>
<Value name="1">
<Value>%Consume</Value>
</Value>
<Value name="2">
<Value>%ContentType</Value>
</Value>
<Value name="3">
<Value>%URL</Value>
</Value>
<Value name="4">
<Value>pathDataType</Value>
</Value>
<Value name="5">
<Value>pageToken</Value>
</Value>
<Value name="6">
<Value>pageSize</Value>
</Value>
<Value name="7">
<Value>pathId</Value>
</Value>
<Value name="8">
<Value>doReconcile</Value>
</Value>
</Data>
<DefaultData>getDataPointsDefaultData</DefaultData>
<Type>%Storage.Persistent</Type>
}

}
