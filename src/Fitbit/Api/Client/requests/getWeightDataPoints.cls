Class Fitbit.Api.Client.requests.getWeightDataPoints Extends Fitbit.Api.Client.requests.GenericRequest [ ProcedureBlock ]
{

Parameter METHOD = "get";

Parameter URL = "/dataTypes/weight/dataPoints";

Property %Consume As %String(MAXLEN = "");

Property %ContentType As %String(MAXLEN = "");

Property %URL As %String(MAXLEN = "") [ InitialExpression = {..#URL} ];

/// pageToken
Property pageToken As %String(MAXLEN = "");

Method LoadHttpRequestObject(ByRef httpRequest As %Net.HttpRequest) As %Status
{
	Set sc = $$$OK
	Set httpRequest.ContentType = ..%ContentType
	Do httpRequest.SetHeader("accept", ..%Consume)

	if (..pageToken '= "")
	{
		do httpRequest.SetParam("pageToken", ..pageToken)
	}

	return sc
}

Storage Default
{
<Data name="getWeightDataPointsDefaultData">
<Subscript>"getWeightDataPoints"</Subscript>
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
<Value>startTime</Value>
</Value>
<Value name="5">
<Value>endTime</Value>
</Value>
<Value name="6">
<Value>pageToken</Value>
</Value>
</Data>
<DefaultData>getWeightDataPointsDefaultData</DefaultData>
<Type>%Storage.Persistent</Type>
}

}
