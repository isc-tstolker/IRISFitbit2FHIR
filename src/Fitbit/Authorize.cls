/// Start OAuth Authorization flow that allows use of Fitbit
Class Fitbit.Authorize Extends %CSP.Page
{

/// https://iris.dev.iscdev.nl/csp/healthshare/connectors/Fitbit.Authorize.cls
ClassMethod OnPage() As %Status [ ServerOnly = 1 ]
{
	&html<<html>
	<head><title>Google Health OAuth2 Authorization</title>
	#(..Style())#
	</head>
	<body>
	<header>
	<h1>Click the Authorize button to login to Google Health and grant access to your data</h1>
	<form method=post action=""><button name=authorize type=submit>Authorize</button></form>
	</header>
	</body>
	</html>>

	return $$$OK
}

/// Style
ClassMethod Style() As %String
{
	&html<<style>
	header {
	background-color: #eee;
	border-radius: 5px;
	padding: 0 0.5em;
	margin: 0 0 1em 0;
	}
	h1 { margin: 0; }
	form { float:left; margin-top:0.5em; }
	div { font-family: Cambria; }
	.where { color: #999; }
	.msg {
	margin-bottom: 0.3em;
	}
	.msg span {
	font-family: monospace;
	color: #fff;
	background-color: #c66;
	padding: 0 1px 1px 0;
	margin: 0 1px;
	}
	.msg span::before { content: '(' }
	.msg span::after { content: ')' }
	</style>>

	return ""
}

/// Google Health Configuration
ClassMethod GetConfig() As %DynamicObject [ CodeMode = Expression ]
{
{
	"client_id": "21595084277-sjf3mf1ug9poi69j1qtg78ac18i2rhhu.apps.googleusercontent.com",
	"project_id": "irisfitbit2fhir",
	"auth_uri": "https://accounts.google.com/o/oauth2/auth",
	"token_uri": "https://oauth2.googleapis.com/token",
	"auth_provider_x509_cert_url": "https://www.googleapis.com/oauth2/v1/certs",
	"client_secret": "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",
	"redirect_uri": "https://iris.dev.iscdev.nl/csp/healthshare/fitbit/Fitbit.OAuth2Redirect.cls"
}
}

/// OnPreHTTP
ClassMethod OnPreHTTP() As %Boolean [ ServerOnly = 1 ]
{
	#dim %request As %CSP.Request
	#dim %response As %CSP.Response
	
	if %request.Method = "POST"
	{
		if %request.IsDefined("authorize")
		{
			// Call Fitbit Authorize endpoint
			// Determine CodeChallenge en CodeVerifier
			set codeVerifier = ##class(%OAuth2.Utils).Base64UrlEncode($System.Encryption.GenCryptRand(32))
			do %session.Set("CodeVerifier", codeVerifier)  // Keep in session

			set config = ##class(Fitbit.Authorize).GetConfig()

			set %response.Redirect = config."auth_uri" _
								    "?response_type=code" _
									"&client_id=" _ config."client_id" _
									"&redirect_uri=" _ config."redirect_uri" _
									"&code_challenge=" _ ##class(%OAuth2.Utils).Base64UrlEncode($System.Encryption.SHAHash(256, codeVerifier)) _
									"&code_challenge_method=S256" _
									"&scope=openid https://www.googleapis.com/auth/googlehealth.settings.readonly https://www.googleapis.com/auth/cloud-platform https://www.googleapis.com/auth/cloud-healthcare https://www.googleapis.com/auth/userinfo.profile https://www.googleapis.com/auth/userinfo.email " _ ##class(Fitbit.Api.Client.bo.Operation).GetRequestedScopes() _
									"&access_type=offline" _
									"&prompt=consent" _
									"&state=" _ "sate"

		}
	}
	
	return 1
}

}
