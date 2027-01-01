/// OAuth2 Token handler for fitbit
Class Fitbit.Api.Client.OAuth2.Token Extends %RegisteredObject
{

XData sampleResponse [ MimeType = application/json ]
{
{
	"access_token": "ya29.a0AUAcZiYUMM7Y1kzhAWOShfVmVtEm6gpbXPBJNuZ-j-IhNEB0mEUY1SW5TwL6x345wCzd_ihx7PwLY1p4SvE40yMx8hdf_fopDpi6QxcRUIQRpbmk0VHMWdd8mlbYhdQW-stCpNiDsfXL8LE9bWtQusdOReil3zRsl06qH58QqKrmqnRAZSC_9-06CzLmqAaT1_Ma_8waCgYKAdwSARASFQHGX2Mi2zi6A27pMdGMd9URd-RRKQ0206",
	"expires_in": 3599,
	"scope": "https://www.googleapis.com/auth/googlehealth.activity_and_fitness.readonly https://www.googleapis.com/auth/googlehealth.health_metrics_and_measurements.readonly https://www.googleapis.com/auth/googlehealth.profile.readonly https://www.googleapis.com/auth/googlehealth.sleep.readonly openid",
	"token_type": "Bearer",
	"id_token": "eyJhbGciOiJSUzI1NiIsImtpZCI6IjllN2I3MTRlOGJmYjRlZjAzYmFjMjU3MGViMzIyYmZiN2Q2ODZlZTkiLCJ0eXAiOiJKV1QifQ.eyJpc3MiOiJodHRwczovL2FjY291bnRzLmdvb2dsZS5jb20iLCJhenAiOiIyMTU5NTA4NDI3Ny1zamYzbWYxdWc5cG9pNjlqMXF0Zzc4YWMxOGkycmhodS5hcHBzLmdvb2dsZXVzZXJjb250ZW50LmNvbSIsImF1ZCI6IjIxNTk1MDg0Mjc3LXNqZjNtZjF1Zzlwb2k2OWoxcXRnNzhhYzE4aTJyaGh1LmFwcHMuZ29vZ2xldXNlcmNvbnRlbnQuY29tIiwic3ViIjoiMTAxMzQxMzk2NTQzODM0NDA2NjIyIiwiYXRfaGFzaCI6IkZnTWlLTk5VSVdubW5YUURSS3daQ3ciLCJpYXQiOjE3OTc1OTg3MjksImV4cCI6MTc5NzYwMjMyOX0.iG0_-cSD47vCnL3MvCgZiBkqrWb5kpt27EdG_VsTNwP3AP-OYKkhsTaQ7QFGcYrL-oM9N4XgbnyZuJzhBaI0yZ15vFgJUje0oc1edj70u0lUCzk292ibj4YlKQ50lxPRWQD4mNbHgrPHa6eUAvGDIsiEB18JSy_XtH5qV4BnDhLwQRKqlXXj6A8eg4NkPPbpdVQfRyRh63dQfXhqUPESOpTFrvexr0TR_sYnIY6rxrZJJ4bAyVVaD7NqGvQAuEMcUYvzTCMW3r8Dl4odqRdkBBMcUgcHA_vuz2IUrRmjmRViP1i0GRg19DO0xQZJJMEDR3pNHZ2qBgi-SHpiLZHHpg"
}
}

/// Get Token with Authorization Code
ClassMethod GetToken(code As %String, codeVerifier As %String, Output sc As %Status) As %DynamicObject
{
	set sc = $$$OK

	try
	{
        set config = ##class(Fitbit.Authorize).GetConfig()
        set request = ##class(%Net.HttpRequest).%New()
        set request.SSLConfiguration = "Default"
        set request.FollowRedirect = 1
        do request.InsertFormData("grant_type", "authorization_code")
        do request.InsertFormData("code", code)
        do request.InsertFormData("client_id", config."client_id")
        do request.InsertFormData("client_secret", config."client_secret")
        do request.InsertFormData("redirect_uri", config."redirect_uri")
        do request.InsertFormData("code_verifier", codeVerifier)
        
        set sc = request.Post(config."token_uri")

        if $$$ISERR(sc) { return {} }

        set token = request.HttpResponse.Data.Read()
        
        if request.HttpResponse.StatusCode '= 200
        {
            set sc = $$$ERROR($$$GeneralError, "HTTP status " _ request.HttpResponse.StatusCode _ ", message: " _ token)
            return {}
        }
        
        return ##class(%DynamicAbstractObject).%FromJSON(token)
	}
	catch ex
	{
		set sc = ex.AsStatus()
        return {}
	}
}

/// Get Token with Client Credentials
ClassMethod GetClientCredentialToken(scopes As %String, Output sc As %Status) As %DynamicObject
{
	set sc = $$$OK

	try
	{
        set config = ##class(Fitbit.Authorize).GetConfig()
        set request = ##class(%Net.HttpRequest).%New()
        set request.SSLConfiguration = "Default"
        set request.FollowRedirect = 1
        do request.InsertFormData("grant_type", "client_credentials")
        do request.InsertFormData("client_id", config."client_id")
        do request.InsertFormData("client_secret", config."client_secret")
        do request.InsertFormData("scopes", scopes)
        
        set sc = request.Post(config."token_uri")

        if $$$ISERR(sc) { return {} }

        set token = request.HttpResponse.Data.Read()
        
        if request.HttpResponse.StatusCode '= 200
        {
            set sc = $$$ERROR($$$GeneralError, "HTTP status " _ request.HttpResponse.StatusCode _ ", message: " _ token)
            return {}
        }
        
        return ##class(%DynamicAbstractObject).%FromJSON(token)
	}
	catch ex
	{
		set sc = ex.AsStatus()
        return {}
	}
}

/// Get new token using refresh
/// https://api.fitbit.com/oauth2/token
///  -H "Authorization: Basic MjI3UDgzOjVhNjhhMTFjMjUxYzhlMzEzYmFlMDc4MzAwNTIzN2Rh"  \
///  -H "Content-Type: application/x-www-form-urlencoded"  \
///  --data "grant_type=refresh_token"  \
///  --data "refresh_token=32ac704aab961d8fea80cc435a1afe938c77d76aa3ebb6bbe6f4f7e6af6041f8"
ClassMethod GetTokenUsingRefresh(refreshToken As %String, Output sc As %Status) As %DynamicObject
{
	set sc = $$$OK

	try
	{
        set config = ##class(Fitbit.Authorize).GetConfig()
        set request = ##class(%Net.HttpRequest).%New()
        set request.SSLConfiguration = "Default"
        set request.FollowRedirect = 1
        do request.InsertFormData("grant_type", "refresh_token")
        do request.InsertFormData("refresh_token", refreshToken)
        do request.InsertFormData("client_id", config."client_id")
        do request.InsertFormData("client_secret", config."client_secret")
        
        set sc = request.Post(config."token_uri")

        if $$$ISERR(sc)
        {
            return {}
        }

        set token = request.HttpResponse.Data.Read()
        
        if request.HttpResponse.StatusCode '= 200
        {
            set sc = $$$ERROR($$$GeneralError, "HTTP status " _ request.HttpResponse.StatusCode _ ", message: " _ token)
            return {}
        }
        
        return ##class(%DynamicAbstractObject).%FromJSON(token)
	}
	catch ex
	{
		set sc = ex.AsStatus()

        return {}
	}
}

}
