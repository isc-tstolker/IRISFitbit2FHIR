/// Get rollup for the specified amount of days
Class Fitbit.Api.Client.requests.getDailyRollUp Extends Fitbit.Api.Client.requests.GenericRequest [ ProcedureBlock ]
{

Parameter METHOD = "post";

Parameter URL = "/dataTypes/{dataType}/dataPoints:dailyRollUp";

Property %Consume As %String(MAXLEN = "");

Property %ContentType As %String(MAXLEN = "") [ InitialExpression = "application/json" ];

Property %URL As %String(MAXLEN = "") [ InitialExpression = {..#URL} ];

/// pathDataType like weight
Property pathDataType As %String(MAXLEN = "");

/// start for dailyRollUp
Property startDate As %String(MAXLEN = "");

/// end for dailyRollUp
Property endDate As %String(MAXLEN = "");

/// windowSizeDays
Property windowSizeDays As %Integer;

/// pageSize
Property pageSize As %Integer;

/// pageToken
Property pageToken As %String(MAXLEN = "");

/// Load the HTTP request
Method LoadHttpRequestObject(ByRef httpRequest As %Net.HttpRequest) As %Status
{
	Set sc = $$$OK
	Set httpRequest.ContentType = ..%ContentType
	Do httpRequest.SetHeader("accept", ..%Consume)

	set ..%URL = $REPLACE(..#URL, "{dataType}", ..pathDataType)

    set message = {
        "range": {
            "start": {
                "date": {
					"year": (+$PIECE(..startDate, "-", 1)),
					"month": (+$PIECE(..startDate, "-", 2)),
					"day": (+$PIECE(..startDate, "-", 3))
				}
            },
            "end": {
                "date": {
					"year": (+$PIECE(..endDate, "-", 1)),
					"month": (+$PIECE(..endDate, "-", 2)),
					"day": (+$PIECE(..endDate, "-", 3))
				}
            }
        }
    }

	if (..windowSizeDays '= "")
	{
		set message.windowSizeDays = ..windowSizeDays
	}

	if (..pageSize '= "")
	{
		set message.pageSize = ..pageSize
	}

	if (..pageToken '= "")
	{
		set message.pageToken = ..pageToken
	}

    do message.%ToJSON(httpRequest.EntityBody)

	return sc
}

Storage Default
{
<Data name="getDailyRollUpDefaultData">
<Subscript>"getDailyRollUp"</Subscript>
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
<Value>startDate</Value>
</Value>
<Value name="6">
<Value>endDate</Value>
</Value>
<Value name="7">
<Value>windowSizeDays</Value>
</Value>
<Value name="8">
<Value>pageSize</Value>
</Value>
<Value name="9">
<Value>pageToken</Value>
</Value>
</Data>
<DefaultData>getDailyRollUpDefaultData</DefaultData>
<Type>%Storage.Persistent</Type>
}

}
