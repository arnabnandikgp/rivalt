import type {ExpectedInstructionError} from './instruction-errors.js';
import {createHash} from 'node:crypto';
import {readFileSync} from 'node:fs';
import type {Address, Instruction} from '@solana/kit';
import {Keypair} from '@solana/web3.js';
export const fixtureKey=(role:string)=>Keypair.fromSeed(createHash('sha256').update(`rivalt/p02/local-only/${role}`).digest());
export const payerKey=()=>Keypair.fromSecretKey(Uint8Array.from(JSON.parse(readFileSync('.local/keys/payer.json','utf8'))));
export type Harness = {
  send(label: string, instructions: Instruction[], signers?: Keypair[], expectedError?: ExpectedInstructionError): Promise<void>;
  read(key: Address): Promise<Buffer | null>;
  rent(bytes: number): Promise<bigint>;
};
