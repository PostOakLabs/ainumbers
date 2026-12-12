# IVMS101 Skeleton Validator

Structural and code-list validation of an IVMS 101.2023 travel-rule payload supplied as a ZERO-PII skeleton: every free-text leaf must be the literal SYNTHETIC or a {"len": n} max-length marker; country/name/address/identifier type codes are validated against the pinned code lists; cardinality, max-length, edition and the C1-C12 constraints (required entities, mutually exclusive natural/legal person branches, legal-name-present, valid address, national-identifier completeness, LEI/RA formats, transfer-path sequence integrity) are checked per the pinned standard. Output is paths, rule ids and verdicts only - the kernel never echoes a leaf value, and any real free-text leaf is refused by path. Exclusions: full ISO-3166 and GLEIF Registration Authority lists are checked at format level only; LEI convention is length-checked only on len markers; C2 date-in-past is evaluated against the pinned 2026-11-01 build date, not a runtime clock.

- Page: https://ainumbers.co/chaingraph/804-ivms101-skeleton-validator.html
- Markdown twin: https://ainumbers.co/chaingraph/804-ivms101-skeleton-validator.md
- MCP tool: validate_ivms101_skeleton (endpoint https://mcp.ainumbers.co/mcp)

## Inputs

- ivms101_edition (string, required)
- payload (object, required)

## Outputs

- valid (boolean, required)
- edition (string, required)
- edition_declared (string,null, optional)
- rules_checked (array, optional)
- violation_count (integer, required)
- violations (array, required)
- errors (array, optional)

## Sample

```json
{
  "ivms101_edition": "101.2023",
  "payload": {
    "originator": [
      {
        "naturalPerson": {
          "name": {
            "nameIdentifier": [
              {
                "primaryIdentifier": {
                  "len": 6
                },
                "secondaryIdentifier": {
                  "len": 5
                },
                "naturalPersonNameIdentifierType": "LEGL"
              }
            ]
          },
          "geographicAddress": [
            {
              "addressType": "HOME",
              "streetName": {
                "len": 12
              },
              "buildingNumber": {
                "len": 3
              },
              "townName": {
                "len": 9
              },
              "postCode": {
                "len": 5
              },
              "country": "DE"
            }
          ],
          "nationalIdentification": {
            "nationalIdentifier": {
              "len": 11
            },
            "nationalIdentifierType": "CCPT",
            "countryOfIssue": "DE"
          },
          "dateAndPlaceOfBirth": {
            "dateOfBirth": "1990-04-01",
            "placeOfBirth": {
              "len": 7
            }
          }
        },
        "accountNumber": [
          "SYNTHETIC"
        ]
      }
    ],
    "beneficiary": [
      {
        "naturalPerson": {
          "name": {
            "nameIdentifier": [
              {
                "primaryIdentifier": {
                  "len": 5
                },
                "naturalPersonNameIdentifierType": "LEGL"
              }
            ]
          },
          "geographicAddress": [
            {
              "addressType": "GEOG",
              "addressLine": [
                {
                  "len": 20
                }
              ],
              "townName": {
                "len": 8
              },
              "country": "FR"
            }
          ]
        }
      }
    ],
    "originatingVASP": {
      "legalPerson": {
        "name": {
          "nameIdentifier": [
            {
              "legalPersonName": {
                "len": 18
              },
              "legalPersonNameIdentifierType": "LEGL"
            }
          ]
        },
        "nationalIdentification": {
          "nationalIdentifier": {
            "len": 20
          },
          "nationalIdentifierType": "LEIX"
        }
      }
    },
    "beneficiaryVASP": {
      "legalPerson": {
        "name": {
          "nameIdentifier": [
            {
              "legalPersonName": {
                "len": 14
              },
              "legalPersonNameIdentifierType": "LEGL"
            }
          ]
        },
        "nationalIdentification": {
          "nationalIdentifier": {
            "len": 20
          },
          "nationalIdentifierType": "LEIX"
        }
      }
    },
    "transferPath": [
      {
        "intermediaryVASP": {
          "legalPerson": {
            "name": {
              "nameIdentifier": [
                {
                  "legalPersonName": {
                    "len": 16
                  },
                  "legalPersonNameIdentifierType": "LEGL"
                }
              ]
            },
            "nationalIdentification": {
              "nationalIdentifier": {
                "len": 20
              },
              "nationalIdentifierType": "LEIX"
            }
          }
        },
        "sequence": 0
      }
    ],
    "payloadMetadata": {
      "payloadVersion": "101.2023",
      "transliterationMethod": []
    }
  }
}
```

## Verify

Run the sample policy_parameters through MCP tool `validate_ivms101_skeleton` at https://mcp.ainumbers.co/mcp (or the page form) and check the returned receipt's execution hash against the ledger at https://ledger.ainumbers.co/. Use synthetic inputs only; never send real personal data.
