/// Notification as received from Fitbit
Class Fitbit.Msg.NotificationRequest Extends (Fitbit.Api.Client.requests.GenericRequest, %JSON.Adaptor)
{

/// Payload
Property Payload As %Stream.GlobalCharacter;

Storage Default
{
<Data name="NotificationRequestDefaultData">
<Subscript>"NotificationRequest"</Subscript>
<Value name="1">
<Value>Payload</Value>
</Value>
</Data>
<DefaultData>NotificationRequestDefaultData</DefaultData>
<Type>%Storage.Persistent</Type>
}

}
