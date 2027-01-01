Class Google.Operation Extends Ens.BusinessOperation [ Inheritance = left, ProcedureBlock ]
{

Parameter ADAPTER = "EnsLib.HTTP.OutboundAdapter";

Property Adapter As EnsLib.HTTP.OutboundAdapter;

/// Common request handler
Method HandleRequest(request As BaseRequest, response As Response) As %Status
{
	set sc = $$$OK
	set pHttpRequestIn = ##class(%Net.HttpRequest).%New()
	set response = ##class(Response).%New()
	$$$QuitOnError(request.LoadHttpRequestObject(pHttpRequestIn))

	set accessToken = ##class(Fitbit.DB.UserTokens).GetAccessTokenForUser("tstolker@gmail.com")

	if (accessToken = "")
	{
		return $$$ERROR($$$GeneralError, "User tstolker@gmail.com has not been authorized yet")
	}

	$$$TRACE(..Adapter.URL _ request.Path)
	#; $$$TRACE(accessToken)
	set pHttpRequestIn.Authorization = "Bearer " _ accessToken

	set sc = ..Adapter.SendFormDataArray(.pHttpResponse, request.Method, pHttpRequestIn, , , ..Adapter.URL _ request.Path)

	if $$$ISERR(sc) && ($SYSTEM.Status.GetErrorCodes(sc) '= $$$EnsErrHTTPStatus)
	{
		return sc
	}

	if $ISOBJECT(pHttpResponse)
	{
		$$$TRACE($PIECE($CLASSNAME(request), ".", *) _" returned " _ pHttpResponse.StatusCode)
		$$$QuitOnError(response.LoadFromResponse(pHttpResponse))
	}

	return sc
}

XData MessageMap
{
<MapItems>
	<MapItem MessageType="Google.BaseRequest">
		<Method>HandleRequest</Method>
	</MapItem>
</MapItems>
}

}