// SPDX-License-Identifier: Apache-2.0
pragma solidity ^0.8.0;

// Importamos el cliente base (que provee la herencia y las funciones _buildChainlinkRequest, etc.)
import "@chainlink/contracts/src/v0.8/ChainlinkClient.sol";
// Importamos la interfaz necesaria para el tipo Chainlink.Request
import "@chainlink/contracts/src/v0.8/interfaces/ChainlinkRequestInterface.sol";
// IMPORTAMOS LA LIBRERÍA AUXILIAR QUE CONTIENE LOS MÉTODOS _add y _addInt
import "@chainlink/contracts/src/v0.8/vendor/RequestHelper.sol";


contract CropInsurance is ChainlinkClient {
    // CORRECCIÓN: Usamos la librería RequestHelper para adjuntar los métodos a la estructura Chainlink.Request
    using RequestHelper for Chainlink.Request;
    
    // Definiciones de Chainlink
    address private oracle;
    bytes32 private jobId;
    uint256 private fee;

    // Estructura para almacenar los datos del seguro y del clima
    struct WeatherData {
        uint256 requestedRainfallMM;
        uint256 receivedRainfallMM;
        bool dataReceived;
    }

    mapping(address => WeatherData) public farmersInsurance;
    uint256 public constant THRESHOLD_RAIN_MM = 50;
    uint256 public constant PAYOUT_AMOUNT = 1 ether;

    // Eventos para rastrear la interacción
    event RainfallReceived(address indexed farmer, uint256 rainfall);
    event ClaimProcessed(address indexed farmer, bool success);

    constructor(address _oracle, bytes32 _jobId, uint256 _fee) {
        _setChainlinkToken(0x01BE235817FA7d53D1294246d29A4E1D2502C66e);
        oracle = _oracle;
        jobId = _jobId;
        fee = _fee;
    }
    
    function enrollInsurance() public payable {
        farmersInsurance[msg.sender] = WeatherData(THRESHOLD_RAIN_MM, 0, false);
    }

    function requestRainfall(string memory location) public {
        require(farmersInsurance[msg.sender].requestedRainfallMM > 0, "No enrolled.");
        
        Chainlink.Request memory request = _buildChainlinkRequest(jobId, address(this), this.fulfill.selector);
        
        // Los métodos _add y _addInt ahora funcionan gracias a la librería RequestHelper
        request._add("get", "https://api.weather-provider.com/data/rainfall");
        request._add("path", "data.daily.rainfall");
        request._addInt("times", 100); 

        bytes32 requestId = _sendChainlinkRequest(request, fee);
        
        emit ChainlinkRequested(requestId); 
    }

    function fulfill(bytes32 _requestId, uint256 _rainfall) public recordChainlinkFulfillment(_requestId) {
        uint256 actualRainfallMM = _rainfall / 100;
        
        address currentFarmer = msg.sender; 

        farmersInsurance[currentFarmer].receivedRainfallMM = actualRainfallMM;
        farmersInsurance[currentFarmer].dataReceived = true;
        
        emit RainfallReceived(currentFarmer, actualRainfallMM);
    }

    function claimPayout() public {
        WeatherData storage insurance = farmersInsurance[msg.sender];
        
        require(insurance.requestedRainfallMM > 0, "No enrolled.");
        require(insurance.dataReceived, "Data not yet received from oracle.");
        
        if (insurance.receivedRainfallMM < insurance.requestedRainfallMM) {
            (bool success,) = msg.sender.call{value: PAYOUT_AMOUNT}("");
            require(success, "Transfer failed.");
            
            emit ClaimProcessed(msg.sender, true);
        } else {
            emit ClaimProcessed(msg.sender, false);
        }
        
        delete farmersInsurance[msg.sender];
    }
}