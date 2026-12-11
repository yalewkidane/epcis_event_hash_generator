

# EPCIS Event Hash Generator

This repository contains a Node.js implementation of an EPCIS event hash generator. It is based on the Python implementation available at [https://github.com/RalphTro/epcis-event-hash-generator](https://github.com/RalphTro/epcis-event-hash-generator).

## Overview
The EPCIS Event Hash Generator is a tool that enables the creation of hash values for EPCIS events using Node.js. These hash values are useful for ensuring data integrity and verifying the authenticity of EPCIS events.

## Features
- Generates hash values for EPCIS events
- Implemented in Node.js for ease of use
- Based on the Python implementation by RalphTro
- Designed to cover a wide range of scenarios
- Open to contributions and improvements

## Installation
To use the EPCIS Event Hash Generator, follow these steps:
1. Clone this repository to your local machine.
2. Make sure you have Node.js installed. If not, you can download it from [https://nodejs.org](https://nodejs.org).
3. Open a terminal or command prompt and navigate to the cloned repository's directory.
4. Go to the src folder using `cd src` 
5. Run the command `npm install` to install the required dependencies.
6. Run the command `npm start` to srart hash generator

## Running as a service
`service.sh` runs the generator either as a local Node process or as the Docker container
from `docker-compose.yml`; the first word `docker` selects the container (or set
`SERVICE_MODE=docker`). Both read `SERVER_PORT` and `DEFAULT_HASH_ALGORITHM` from `.env`.

```sh
./service.sh start            # local, background: node index.js from src/, log in logs/service.log
./service.sh status           # pid, health, default algorithm
./service.sh restart          # after a change to .env
./service.sh stop
./service.sh logs

./service.sh docker start     # docker compose up -d with the published yaledoc image
./service.sh docker status
./service.sh docker restart   # recreate the container after a .env change
./service.sh docker build     # build the image from src/ (docker-compose-build.yml) and run it
./service.sh docker stop      # stop the container (kept; start brings it back)
./service.sh docker down      # remove the container
./service.sh docker logs

./service.sh check [algorithm]   # hash one sample ObjectEvent through the running service; sha256 is verified
```

Both modes bind the same port, so the script refuses to start one while the other runs.
`docker build` runs the image built from your working copy; a later `docker restart` or
`docker start` goes back to the published image from `docker-compose.yml`. Publishing a new
version is still `./dockerBuildPush.sh` (update `VERSION` first).

## Usage
To generate a hash value for an EPCIS event, follow these steps:
1. Prepare your EPCIS event in the json format. As shown bellow
![Alt text](doc/Images/request.PNG?raw=true "Title")
2. Send Post request `http://IP:7085/epcis/hash/events`
3. You will get the event has a response
![Alt text](doc/Images/response.PNG?raw=true "Title")

## JSON Example
An example JSON file is provided in the "doc/examples" directory. You can use this file as a reference to understand the required format for the EPCIS event data.

To generate the hash value for this example JSON file, follow the usage instructions mentioned above.


## Contribution
Contributions to the EPCIS Event Hash Generator are welcome. If you encounter any problems or have ideas for improvements, please feel free to open an issue or submit a pull request on GitHub.

## License
This project is licensed under the [MIT License](LICENSE). Please see the LICENSE file for more details.

## Contact
If you have any questions or need further assistance, you can reach out to the project maintainer at [yalewkidane@gmail.com](mailto:yalewkidane@gmail.com).