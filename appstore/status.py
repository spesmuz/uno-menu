import os, time, jwt, requests
now=int(time.time())
t=jwt.encode({"iss":os.environ["ASC_ISSUER_ID"],"iat":now,"exp":now+600,"aud":"appstoreconnect-v1"},os.environ["ASC_KEY_P8"],algorithm="ES256",headers={"kid":os.environ["ASC_KEY_ID"],"typ":"JWT"})
H={"Authorization":"Bearer "+t}
A="https://api.appstoreconnect.apple.com"
app=requests.get(A+"/v1/apps",params={"filter[bundleId]":"uz.uno.airways"},headers=H).json()["data"][0]["id"]
for v in requests.get(A+f"/v1/apps/{app}/appStoreVersions",params={"limit":5},headers=H).json()["data"]:
    a=v["attributes"]; print("VERSION",a.get("versionString"),a.get("appVersionState") or a.get("appStoreState"),a.get("createdDate"))
for s in requests.get(A+"/v1/reviewSubmissions",params={"filter[app]":app,"limit":5},headers=H).json()["data"]:
    print("SUBMISSION",s["attributes"].get("state"),s["attributes"].get("submittedDate"))
r=requests.get("https://itunes.apple.com/lookup",params={"id":app,"country":"uz"}).json()
print("PUBLIC",r.get("resultCount"),[(x.get("trackName"),x.get("version"),x.get("trackViewUrl")) for x in r.get("results",[])])

for s_ in requests.get(A+"/v1/reviewSubmissions",params={"filter[app]":app,"limit":5,"include":"items"},headers=H).json().get("data",[]):
    it=requests.get(A+f"/v1/reviewSubmissions/{s_['id']}/items",headers=H).json().get("data",[])
    print("SUB",s_["id"][:8],s_["attributes"].get("state"),s_["attributes"].get("submittedDate"),[i["attributes"].get("state") for i in it])

# latest uploaded builds: version, build number, processing state, TestFlight (internal) state
bj=requests.get(A+"/v1/builds",params={"filter[app]":app,"sort":"-uploadedDate","limit":6,"include":"preReleaseVersion,buildBetaDetail"},headers=H).json()
inc={(x["type"],x["id"]):x for x in bj.get("included",[])}
for b in bj.get("data",[]):
    a=b["attributes"]; rel=b.get("relationships",{})
    pv=inc.get(("preReleaseVersions",(rel.get("preReleaseVersion",{}).get("data") or {}).get("id")),{}).get("attributes",{}).get("version")
    bd=inc.get(("buildBetaDetails",(rel.get("buildBetaDetail",{}).get("data") or {}).get("id")),{}).get("attributes",{})
    print("BUILD",pv,a.get("version"),a.get("processingState"),a.get("uploadedDate"),"expired" if a.get("expired") else "","internal:",bd.get("internalBuildState"),"external:",bd.get("externalBuildState"),"enc:",a.get("usesNonExemptEncryption"),"bd:",bool(bd))

# beta groups and which recent builds they have
for g in requests.get(A+"/v1/betaGroups",params={"filter[app]":app,"limit":10},headers=H).json().get("data",[]):
    ga=g["attributes"]; bl=requests.get(A+f"/v1/betaGroups/{g['id']}/builds",params={"limit":50},headers=H).json(); bl["data"]=sorted(bl.get("data",[]),key=lambda x:x["attributes"].get("uploadedDate",""),reverse=True)[:3]
    print("GROUP",ga.get("name"),"internal" if ga.get("isInternalGroup") else "external","autoBuilds:",ga.get("hasAccessToAllBuilds"),[x["attributes"].get("version") for x in bl.get("data",[])], bl.get("errors"))

# full detail of the newest build (why TestFlight has not opened it yet)
nb=bj.get("data",[None])[0]
if nb:
    for rel in ("buildBetaDetail","betaAppReviewSubmission","appEncryptionDeclaration","betaBuildLocalizations"):
        rr=requests.get(A+f"/v1/builds/{nb['id']}/{rel}",headers=H)
        print("NB",rel,rr.status_code,str(rr.json())[:300])
