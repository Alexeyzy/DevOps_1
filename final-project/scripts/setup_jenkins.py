#!/usr/bin/env python3
"""Create the Jenkins GitOps credential and pipeline using local port-forward."""
import base64
import getpass
import http.cookiejar
import json
import subprocess
import urllib.error
import urllib.request
import xml.etree.ElementTree as ET

URL = 'http://127.0.0.1:8080'
JOB = 'django-final-ci-cd'
CREDENTIAL = 'github-gitops'
cluster = subprocess.check_output(['terraform', 'output', '-raw', 'cluster_name'], text=True).strip()
context = subprocess.check_output(['kubectl', 'config', 'current-context'], text=True).strip()
if not context.endswith('/' + cluster) and context != cluster:
    raise SystemExit('Wrong Kubernetes context. Stop.')
password = base64.b64decode(subprocess.check_output(['kubectl', '-n', 'jenkins', 'get', 'secret', 'jenkins', '-o', 'jsonpath={.data.jenkins-admin-password}'])).decode()
auth = base64.b64encode(f'admin:{password}'.encode()).decode()
opener = urllib.request.build_opener(urllib.request.HTTPCookieProcessor(http.cookiejar.CookieJar()))
headers = {'Authorization': 'Basic ' + auth}


def request(path, data=None, content_type='application/xml'):
    req = urllib.request.Request(URL + path, data=data, headers={**headers, 'Content-Type': content_type})
    with opener.open(req, timeout=60) as response:
        return response.read()


def exists(path):
    try:
        request(path)
        return True
    except urllib.error.HTTPError as e:
        if e.code == 404:
            return False
        raise


crumb = json.loads(request('/crumbIssuer/api/json'))
headers[crumb['crumbRequestField']] = crumb['crumb']
print('Jenkins authentication OK')
credential_path = '/credentials/store/system/domain/_/credential/' + CREDENTIAL + '/api/json'
if not exists(credential_path):
    token = getpass.getpass('GitHub GitOps token (Contents read/write; not displayed): ')
    if not token:
        raise SystemExit('Token is empty.')
    credential = ET.Element('com.cloudbees.plugins.credentials.impl.UsernamePasswordCredentialsImpl')
    for k, v in {'scope': 'GLOBAL', 'id': CREDENTIAL, 'description': 'GitOps final-project branch', 'username': 'Alexeyzy', 'password': token}.items():
        ET.SubElement(credential, k).text = v
    request('/credentials/store/system/domain/_/createCredentials', ET.tostring(credential))
    print('GitOps credential created.')
else:
    print('Using existing GitOps credential.')

job = b'''<flow-definition>
<description>Django final project CI/CD with Kaniko and Argo CD</description><keepDependencies>false</keepDependencies><properties/>
<definition class="org.jenkinsci.plugins.workflow.cps.CpsScmFlowDefinition">
<scm class="hudson.plugins.git.GitSCM"><configVersion>2</configVersion><userRemoteConfigs><hudson.plugins.git.UserRemoteConfig><url>https://github.com/Alexeyzy/DevOps_1.git</url></hudson.plugins.git.UserRemoteConfig></userRemoteConfigs><branches><hudson.plugins.git.BranchSpec><name>*/final-project</name></hudson.plugins.git.BranchSpec></branches><extensions/></scm>
<scriptPath>final-project/Django/Jenkinsfile</scriptPath><lightweight>true</lightweight></definition><triggers/><disabled>false</disabled></flow-definition>'''
if not exists('/job/' + JOB + '/api/json'):
    request('/createItem?name=' + JOB, job)
    print('Pipeline created.')
else:
    print('Pipeline already exists.')
request('/job/' + JOB + '/build', b'')
print('Build requested:', JOB)
