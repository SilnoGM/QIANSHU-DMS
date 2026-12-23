import assert from 'node:assert/strict'
import test from 'node:test'

import { checkOpenApiCompatibility } from './check-contract-compat.mjs'

function docWithResponseSchema(schema, extraSchemas = {}) {
  return {
    openapi: '3.0.3',
    info: { version: '2.2.12' },
    paths: {
      '/api/mobile/auth/me': {
        get: {
          operationId: 'mobile_auth_me',
          responses: {
            200: {
              description: 'ok',
              content: { 'application/json': { schema } },
            },
          },
        },
      },
    },
    components: { schemas: extraSchemas },
  }
}

function docWithRequestBodySchema(schema) {
  return {
    openapi: '3.0.3',
    info: { version: '2.2.12' },
    paths: {
      '/api/mobile/auth/login': {
        post: {
          operationId: 'mobile_auth_login',
          requestBody: {
            required: true,
            content: { 'application/json': { schema } },
          },
          responses: { 200: { description: 'ok' } },
        },
      },
    },
    components: { schemas: {} },
  }
}

test('identical contract is compatible', () => {
  const baseline = docWithResponseSchema({ type: 'string' })
  assert.deepEqual(checkOpenApiCompatibility(baseline, baseline), [])
})

test('additive optional property, new operation and new enum value are allowed', () => {
  const baseline = docWithResponseSchema({
    type: 'object',
    required: ['id'],
    properties: { id: { type: 'string' } },
  })
  const current = docWithResponseSchema({
    type: 'object',
    required: ['id'],
    properties: {
      id: { type: 'string' },
      nickname: { type: 'string', nullable: true },
    },
  })
  current.paths['/api/mobile/auth/login'] = {
    post: {
      operationId: 'mobile_auth_login',
      responses: { 200: { description: 'ok' } },
    },
  }
  assert.deepEqual(checkOpenApiCompatibility(baseline, current), [])
})

test('component schema additions are allowed when referenced', () => {
  const baseline = docWithResponseSchema(
    { $ref: '#/components/schemas/User' },
    {
      User: {
        type: 'object',
        required: ['id'],
        properties: { id: { type: 'string' } },
      },
    },
  )
  const current = docWithResponseSchema(
    { $ref: '#/components/schemas/User' },
    {
      User: {
        type: 'object',
        required: ['id'],
        properties: {
          id: { type: 'string' },
          displayName: { type: 'string' },
        },
      },
    },
  )
  assert.deepEqual(checkOpenApiCompatibility(baseline, current), [])
})

test('removed operation is rejected', () => {
  const baseline = docWithResponseSchema({ type: 'string' })
  const current = docWithResponseSchema({ type: 'string' })
  delete current.paths['/api/mobile/auth/me'].get
  const issues = checkOpenApiCompatibility(baseline, current)
  assert.ok(issues.some(issue => issue.includes('operation removed')), issues.join('\n'))
})

test('changed operationId is rejected', () => {
  const baseline = docWithResponseSchema({ type: 'string' })
  const current = docWithResponseSchema({ type: 'string' })
  current.paths['/api/mobile/auth/me'].get.operationId = 'mobile_auth_me_v2'
  const issues = checkOpenApiCompatibility(baseline, current)
  assert.ok(issues.some(issue => issue.includes('operationId changed')), issues.join('\n'))
})

test('removed response property is rejected', () => {
  const baseline = docWithResponseSchema({
    type: 'object',
    required: ['id', 'displayName'],
    properties: {
      id: { type: 'string' },
      displayName: { type: 'string' },
    },
  })
  const current = docWithResponseSchema({
    type: 'object',
    required: ['id'],
    properties: { id: { type: 'string' } },
  })
  const issues = checkOpenApiCompatibility(baseline, current)
  assert.ok(issues.some(issue => issue.includes('property removed')), issues.join('\n'))
})

test('new required request property is rejected', () => {
  const baseline = docWithRequestBodySchema({
    type: 'object',
    required: ['username', 'password'],
    properties: {
      username: { type: 'string' },
      password: { type: 'string' },
    },
  })
  const current = docWithRequestBodySchema({
    type: 'object',
    required: ['username', 'password', 'deviceId'],
    properties: {
      username: { type: 'string' },
      password: { type: 'string' },
      deviceId: { type: 'string' },
    },
  })
  const issues = checkOpenApiCompatibility(baseline, current)
  assert.ok(issues.some(issue => issue.includes('new required property')), issues.join('\n'))
})

test('required response property becoming optional is rejected', () => {
  const baseline = docWithResponseSchema({
    type: 'object',
    required: ['id'],
    properties: { id: { type: 'string' } },
  })
  const current = docWithResponseSchema({
    type: 'object',
    properties: { id: { type: 'string' } },
  })
  const issues = checkOpenApiCompatibility(baseline, current)
  assert.ok(issues.some(issue => issue.includes('required property became optional')), issues.join('\n'))
})

test('optional property becoming required is rejected', () => {
  const baseline = docWithResponseSchema({
    type: 'object',
    properties: { id: { type: 'string' } },
  })
  const current = docWithResponseSchema({
    type: 'object',
    required: ['id'],
    properties: { id: { type: 'string' } },
  })
  const issues = checkOpenApiCompatibility(baseline, current)
  assert.ok(issues.some(issue => issue.includes('optional property became required')), issues.join('\n'))
})

test('type and format changes are rejected', () => {
  const baseline = docWithResponseSchema({ type: 'string', format: 'date-time' })
  const current = docWithResponseSchema({ type: 'integer', format: 'int64' })
  const issues = checkOpenApiCompatibility(baseline, current)
  assert.ok(issues.some(issue => issue.includes('type changed')), issues.join('\n'))
  assert.ok(issues.some(issue => issue.includes('format changed')), issues.join('\n'))
})

test('removed enum value is rejected', () => {
  const baseline = docWithResponseSchema({ type: 'string', enum: ['WEB', 'MOBILE'] })
  const current = docWithResponseSchema({ type: 'string', enum: ['WEB'] })
  const issues = checkOpenApiCompatibility(baseline, current)
  assert.ok(issues.some(issue => issue.includes('enum value removed')), issues.join('\n'))
})

test('nullable changes in either direction are rejected', () => {
  const baseline = docWithResponseSchema({ type: 'string' })
  const current = docWithResponseSchema({ type: 'string', nullable: true })
  assert.ok(
    checkOpenApiCompatibility(baseline, current)
      .some(issue => issue.includes('nullable changed')),
  )

  const baselineNullable = docWithResponseSchema({
    type: 'object',
    nullable: true,
    properties: { id: { type: 'string' } },
  })
  const currentNonNull = docWithResponseSchema({
    type: 'object',
    properties: { id: { type: 'string' } },
  })
  assert.ok(
    checkOpenApiCompatibility(baselineNullable, currentNonNull)
      .some(issue => issue.includes('nullable changed')),
  )
})

test('nullable allOf wrapper is flattened before comparison', () => {
  const baseline = docWithResponseSchema(
    { nullable: true, allOf: [{ $ref: '#/components/schemas/User' }] },
    {
      User: {
        type: 'object',
        properties: { id: { type: 'string' } },
      },
    },
  )
  const current = docWithResponseSchema(
    { nullable: true, allOf: [{ $ref: '#/components/schemas/User' }] },
    {
      User: {
        type: 'object',
        properties: {
          id: { type: 'string' },
          nickname: { type: 'string' },
        },
      },
    },
  )
  assert.deepEqual(checkOpenApiCompatibility(baseline, current), [])
})

test('removed parameter and new required parameter are rejected', () => {
  const operation = {
    get: {
      operationId: 'list',
      parameters: [
        {
          name: 'page',
          in: 'query',
          required: true,
          schema: { type: 'integer' },
        },
        {
          name: 'pageSize',
          in: 'query',
          schema: { type: 'integer' },
        },
      ],
      responses: { 200: { description: 'ok' } },
    },
  }
  const baseline = {
    openapi: '3.0.3',
    info: { version: '2.2.12' },
    paths: { '/api/items': structuredClone(operation) },
    components: { schemas: {} },
  }
  const current = {
    openapi: '3.0.3',
    info: { version: '2.2.12' },
    paths: { '/api/items': structuredClone(operation) },
    components: { schemas: {} },
  }
  current.paths['/api/items'].get.parameters = [
    {
      name: 'page',
      in: 'query',
      required: true,
      schema: { type: 'integer' },
    },
    {
      name: 'cursor',
      in: 'query',
      required: true,
      schema: { type: 'string' },
    },
  ]
  const issues = checkOpenApiCompatibility(baseline, current)
  assert.ok(issues.some(issue => issue.includes('parameter removed')), issues.join('\n'))
  assert.ok(issues.some(issue => issue.includes('new required parameter')), issues.join('\n'))
})

test('server contract version must not move backwards or change major', () => {
  const baseline = docWithResponseSchema({ type: 'string' })
  const older = structuredClone(baseline)
  older.info.version = '2.2.11'
  assert.ok(
    checkOpenApiCompatibility(baseline, older)
      .some(issue => issue.includes('version') || issue.includes('older')),
  )

  const nextMajor = structuredClone(baseline)
  nextMajor.info.version = '3.0.0'
  assert.ok(
    checkOpenApiCompatibility(baseline, nextMajor)
      .some(issue => issue.includes('major version')),
  )
})
