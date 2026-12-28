/**
 * File: amplify/functions/shared/ddb-pagination.ts
 * Purpose: Shared DynamoDB pagination helpers that loop over LastEvaluatedKey
 *          so queries and scans never silently truncate at the 1 MB page limit.
 */

import {
  DynamoDBDocumentClient,
  QueryCommand,
  QueryCommandInput,
  ScanCommand,
  ScanCommandInput,
} from '@aws-sdk/lib-dynamodb';

/**
 * Executes a DynamoDB QueryCommand across all pages until LastEvaluatedKey is exhausted.
 */
export async function queryAll(
  ddb: DynamoDBDocumentClient,
  input: QueryCommandInput
): Promise<Record<string, unknown>[]> {
  const items: Record<string, unknown>[] = [];
  let exclusiveStartKey: Record<string, unknown> | undefined = input.ExclusiveStartKey as
    | Record<string, unknown>
    | undefined;

  do {
    const res = await ddb.send(
      new QueryCommand({
        ...input,
        ExclusiveStartKey: exclusiveStartKey,
      })
    );
    if (res.Items) {
      items.push(...(res.Items as Record<string, unknown>[]));
    }
    exclusiveStartKey = res.LastEvaluatedKey as Record<string, unknown> | undefined;
  } while (exclusiveStartKey);

  return items;
}

/**
 * Executes a DynamoDB ScanCommand across all pages until LastEvaluatedKey is exhausted.
 */
export async function scanAll(
  ddb: DynamoDBDocumentClient,
  input: ScanCommandInput
): Promise<Record<string, unknown>[]> {
  const items: Record<string, unknown>[] = [];
  let exclusiveStartKey: Record<string, unknown> | undefined = input.ExclusiveStartKey as
    | Record<string, unknown>
    | undefined;

  do {
    const res = await ddb.send(
      new ScanCommand({
        ...input,
        ExclusiveStartKey: exclusiveStartKey,
      })
    );
    if (res.Items) {
      items.push(...(res.Items as Record<string, unknown>[]));
    }
    exclusiveStartKey = res.LastEvaluatedKey as Record<string, unknown> | undefined;
  } while (exclusiveStartKey);

  return items;
}
