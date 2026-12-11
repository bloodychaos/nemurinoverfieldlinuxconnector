# About this script
Basically it's the Overfield Private Server connector for Linux. This script will modify some files to allow you to connect to Nemurin's OverField private server. The script is provided as is.

# What this script does
Basically update your hosts file to point to Nemurin's private server located at [Nemurin.moe](https://overfield-client-download.nemurin.moe/#en). It will also check for your GameAssembly.dll in the OverField directory and patch it if it's unpatched. These are edited so that number-based login works.

# Disclaimer
The script was written partially by me but had Claude AI to clean up some formatting. In addition, Claude AI was used on the DLL patching as I couldn't get it to work 100% (skill issues).

# How to use
1. Head over to [Nemurin.moe](https://overfield-client-download.nemurin.moe/#en)
2. Scroll to "2. Full client + connection tool" and download the zip file. It's about 23 GB. 
3. Download the Linux connector.
4. Extract the full client zip to your desired location. Download the overfield_setup.sh to the same directory.
5. In the terminal, run `chmod +x overfield_setup.sh`
6. Then run `overfield_setup.sh`
