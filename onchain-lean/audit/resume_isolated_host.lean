import Lean.Data.Json
import ResumeIsolatedRule

/-! The host receives only the signed account projection and instruction
bytes. It predicts the code and the entire unchanged bank projection. -/
open Lean Program.ResumeIsolatedRule

local instance : FromJson UInt8 := ⟨fun j => do
  let n ← j.getNat?
  unless n < 256 do throw "byte out of range"
  return UInt8.ofNat n⟩
local instance : ToJson UInt8 := ⟨fun n => toJson n.toNat⟩

structure Image where
  address : List UInt8
  program : List UInt8
  writable : Bool
  signer : Bool
  executable : Bool
  data : List UInt8
  lamports : String
  deriving FromJson, ToJson

structure Bank where
  ix : List UInt8
  accounts : List Image
  deriving FromJson

def fixture (b : Bank) : Except String Json := do
  unless b.accounts.all (fun a => a.address.length == 32 && a.program.length == 32) do
    throw "invalid address width"
  let signed := b.accounts.head?.any (·.signer)
  let risk := b.accounts[5]?
  let original := risk.any fun r => !(b.accounts.take 5).any (·.address == r.address)
  let code := reason b.ix b.accounts.length signed original (risk.any (·.writable))
  return Json.mkObj [("code",toJson code.toNat),("post",toJson b.accounts),
    ("calls",.arr #[]),("events",.arr #[])]

def main : IO Unit := do
  let input ← IO.getStdin
  repeat
    let line ← input.getLine
    if line.isEmpty then break
    match Json.parse line >>= fromJson? >>= fixture with
    | .ok out => IO.println out.compress
    | .error e => throw (IO.userError e)
