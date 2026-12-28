//
//  DefaultRequestBuilder.swift
//  NetworkRetry
//
//  Created by Shivam Sinha on 28/12/26.
//

import Foundation

public struct DefaultRequestBuilder: RequestBuilder {

    public init() {}

    public func buildRequest(from endpoint: EndPoint) throws -> URLRequest {
        var request = URLRequest(url: endpoint.baseUrl.appendingPathComponent(endpoint.path))
        request.httpMethod = endpoint.method.rawValue
        request.httpBody = endpoint.body
        for (field, value) in endpoint.headers {
            request.setValue(value, forHTTPHeaderField: field)
        }
        if let key = endpoint.idempotencyKey {
            request.setValue(key, forHTTPHeaderField: HTTPHeader.idempotencyKey)
        }
        return request
    }
}
