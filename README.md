# ntnxV4api-3tier-app

<p>Ansible playbooks to deploy 3-tier Tasks Laravel web app with MySQL dbserver (on Nutanix AHV), nginx web servers and load-balancer on AWS.</p>
<p>The main playbook has copious comments: ntnxawsplay.yaml</p>

<h2>Application Architecture</h2>
<p>This 3 tier application, a webapp, is deployed, using Ansible, with mySQL as the back-end database.  Two nginx servers make up the middle layer and the front-end loadbalancer is implemented using HAProxy.  The latter two layers are deployed onto AWS (single AZ!) and the database server is deployed onto a Nutanix AHV cluster.  The database layer and the middle webserver layer communicate over a (reverse) ssh tunnel - this means there's no need for an AWS site-site vpn and once the app has been deployed any user anywhere from any device with a browser can enter the public IP address of the loadbalancer and get to the Task Manager webapp.</p>

<h2>Pre-requisites</h2>
<p>I used a Rocky 9 workstation VM running on a Nutanix AHV Cluster</p>
<ol>
     <li>Ansible core 2.14.18</li>
     <li>Nutanix Ansible Module: https://github.com/nutanix/nutanix.ansible - great blog walk-thru: https://www.nutanix.dev/2022/08/05/getting-started-with-the-nutanix-ansible-module/</li>
     <li>AWS Account with valid API key and secret key (allowing full admin rights), if you can run the aws cli then you should be good with the permissions you have.  run: "$aws sts get-caller-identity" to test connectivity to your AWS account, your account number should be returned.</li>
     <li>AWS VPC including subnet, key pair (pem file) and inbound security group rules - or the playbook setupVpc.yaml will do it all for you - see the comments in the playbook.</li>
     <li>Nutanix AHV based cluster managed by Prism Central (PC), with admin credentials</li>
     <li>Rocky 9 AHV disk image, from here: https://dl.rockylinux.org/pub/rocky/9/images/x86_64/Rocky-9-GenericCloud-Base.latest.x86_64.qcow2
 (or you can make your own - should be cloud-init enabled)- the getImageplay.yaml Ansible playbook will fetch the image for you - edit vars/vars.yaml first.  See also the Versions section below.
</ol>
<h1>How to install and get the webapp working</h1>
This repo: https://github.com/hardevsanghera/createRocky9XrdpAhvVm.git will build a Rocky 9 workstation VM with all required software/packages to successfully run these ansible playbooks / scripts.
<ol>
     <li>verify pre-reqs above</li>
     <li>$git clone [this repo]</li>
     <li>edit vars/vars.yaml to reflect your Prism Central PC and Nutanix Cluster - just the variables marked EDIT</li>
     <li>Optional: edit varsaws/varsaws.yaml to reflect your target AWS VPC - used by setupVpc.yaml playbook which sets up an AWS VPC to deploy into</li>
     <li>$ ansible-playbook getImageplay.yaml - Or you can use the PC UI to upload the image as Rocky9.ansible.qcow2 from the URI above.</li>
     <li>$ aws configure --profile ntnx-vpc # Enter, at least, your "AWS Access Key ID" and "AWS Secret Access Key"</li>
     <li>$ AWS_PROFILE=ntnx-vpc aws ec2 delete-key-pair --key-name NTNXkp --region us-west-2 </li>
     <li>$ AWS_PROFILE=ntnx-vpc ansible-playbook setupVpc.yaml - deply the AWS VPC parts
     <li>$ AWS_PROFILE=ntnx-vpc ansible-playbook ntnxawsplay.yaml - deploy the 3-tier Laravel Tasks application into your AWS VPC and Nutanix Cluster</li>
</ol>
<p>The last task to be run will print out the public IP addresses of the loadbalancer (HAProxy) and the two webservers.  In addition  if an email address is entered and enabled in vars/vars.yaml a completion email is sent out [You must setup the email server to use - I don't deploy one.  In my setup I used Postfix on Ubuntu and Google SNMP servers].  Point your browser to the IP address of the loadbalancer and you will be routed through to the Task Manager webapp.</p>
For example:
<code>
     TASK [(24 of 24) Print out IP addresses, open a web browser tab at the HAProxy IP address] *************
ok: [localhost] => {
    "msg": "HAProxy/loadbalancer IP: 54.200.48.999     Webserver1of2 IP: 34.213.123.999 Webserver2of2 IP: 52.27.145.999"
}
</code>
<h1>Timings</h1>
On average complete deployment (not including the image upload) for the main ntnxawsplay.yaml (ie. the whole 3-tier application and components) takes about 20-30 minutes.  This is because the VMs have to install packages and updates as well as perform the installtion and customization of the application.
<h2>Demo Flow</h2>
<p>Try it out a few times to get used to the timings - things can take 20-30 minutes to deploy plus timing for database clones if you move on to a Nutanix Database Service (aka Era) demo.  Best have things pre-deployed and show how additional deployments are done.
<ul>
     <li>Show full deployment (pre-deployed)</li>
     <li>Show / talk through components</li>
     <li>Ask attendees to enter Tasks via the their devices (use public IP Address of the loadbalancer or public IP address of either webserver</li>
     <li>Show a database clone happening</li>
     <li>Delete some tasks</li>
     <li>mySQL Workbench (from your workstation will do it) to connect to the original and clones datbases and show difference in data.</li>
     <li>For the demo any passwords / userids you would have entered in vars/vars.yaml.
</ul>
<h2>Tear Down/Delete</h2>
<p>No Delete logic is implemented, you will need to manually (via UI) delete:
     <ol>
          <li>AWS instances (x3) in your VPC ** IF YOU DO NOT STOP/TERMINATE THESE YOU WILL ACRUE CHARGES **</li>
          <li>AWS VPC (figure out the correct order to delete the subnets, security group, route table, IGW, other</li>
          <li>AWS EC2 key pair</li>
          <li>Nutanix AHV database server VM</li>
     </ol>
<p>The playbook destroyVpc-DO-NOT-USE.yaml is provided to tear down the VPC created by playbook setupVpc.yaml.  Really, DO NOT USE it unless you understand exactly what it does, it does very little validation/chacking before deleting things in AWS, in any case your will have to manually stop then delete the AWS instances.
<h2>Versions</h2>
<p>Tested and working with:
<ul>
  <li>Ansible Workstation: Rocky Linux 9.9</li>
  <li>AOS: 7.6.0.8</li>
  <li>Prism Central (PC): pc7.6.0.6</li>
  <li>Ansible-core: 2.14.18 (Python 3.9.25)</li>
  <li>Ansible: not installed separately</li>
  <li>Database VM: Rocky 9</li>
  <li>AWS CLI: aws-cli/2.33.0 Python/3.9.25 Linux/5.14.0-741.28.1.el9_9.x86_64 source/x86_64.rocky.9</li>
  <li>Nutanix Ansible Module: nutanix.ncp 1.9.0</li>
</ul>
<h1>Issues and Observations</h1>
<ul>
     <li>The ssh tunnels between the webservers and the database server will drop after about 2 hours - beware if demoing, advise setup maybe 45 minutes before needed.</li>
     <li>Timing:  There are "pause" tasks implemenetd in the playbook as sometimes the VMs have not quite customized or other reasons.  These should be long enough but you may need to vary them sometimes.</li>
     <li>"Unable to connect" message - on occasion the playbook task trying to connect to any of the VMs will error "could not connect" or similar message.  I advise simply to delete everything created so far and re-running the playbook.</li>
     <li>Sometimes I got "AWS was not able to validate the provided access credentials" when running a playbook - check the time on your workstation - if it's out by only a few minutes then AWS will not accept your credentials.  Set the current time on your workstation to fix.  </li>
</ul>
