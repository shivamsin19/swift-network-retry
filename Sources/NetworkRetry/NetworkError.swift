//
//  NetworkError.swift
//  NetworkRetry
//
//  Created by Shivam Sinha on 28/12/26.
//

import Foundation

public enum NetworkError: Error {

    case unauthorized
    case badRequest(statusCode: Int)
    case serverError(statusCode: Int)
    case httpError(statusCode: Int)

    case noInternet
    case timeout
    case cancelled
    case invalidResponse
    case transportError(Error)
}

extension NetworkError: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .unauthorized:
            return "Unauthorized. Please authenticate again."
        case .badRequest(let statusCode):
            return "Bad Request. Status code: \(statusCode)"
        case .serverError(let statusCode):
            return "Server Error. Status code: \(statusCode)"
        case .httpError(let statusCode):
            return "HTTP Error. Status code: \(statusCode)"
        case .noInternet:
            return "No Internet Connection"
        case .timeout:
            return "Request timed out"
        case .cancelled:
            return "Request cancelled"
        case .invalidResponse:
            return "Invalid response"
        case .transportError(let error):
            return error.localizedDescription
        }
    }
}
