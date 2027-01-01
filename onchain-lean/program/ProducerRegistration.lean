import ProducerEnroll
import ProducerBank
import FirmWriteRule
import LaneEndWire

namespace Program.ProducerRegistration
open LeanSVM LeanSVM.Verify Venue Wire CashWire
open FirmWriteRule (Runtime record cfgTag permission)
open Governance (asBytes)
open MakerInitRule (fresh part)

def selector : Bytes := [148,253,56,234,31,33,225,11]

def marginSeeds (o : Raw) (ix : Bytes) :=
  [[109,97,114,103,105,110],asBytes o.account.key,part ix 8 4]

def registrationSeeds (ix : Bytes) := [[109,97,107,101,114],part ix 8 4]

def rent (rt : Runtime) (n : Nat) := (n + 128)*rt.rate

def cost (rt : Runtime) := rent rt 1698 + rent rt 215

def marginData (dom o : Raw) (ix : Bytes) (mb : UInt8) :=
  MakerExitRequest.marginTag ++ [7,mb] ++ asBytes dom.account.key ++ asBytes o.account.key ++
  part ix 8 4 ++ [0,1] ++ List.replicate 21 0 ++ encode 8 1 ++ List.replicate 1589 0

def registrationData (dom o margin producer code : Raw) (ix : Bytes) (rb : UInt8) :=
  MakerExitRule.tag ++ [7,rb] ++ part ix 8 4 ++ asBytes dom.account.key ++ asBytes o.account.key ++
  asBytes margin.account.key ++ asBytes producer.account.key ++ asBytes code.account.key ++
  part ix 12 32 ++ encode 8 1 ++ [1]

def allocated (rt : Runtime) (a : Raw) (data : Bytes) :=
  {a with account := {a.account with program := rt.env.clearing},data := data}

/-- Each stage records an attempted System call. An insufficient balance
is a refusal from the callee and still counts as a call. -/
def firstCall (rt : Runtime) (ix : Bytes) (accounts : List Raw) (funds : List Nat) :
    Option UInt8 := do
  let gov::o::cfg::dom::m::_::_::_::sys::_ := accounts | none
  let _::_::_::_::0::_::_::_::_::_ := funds | none
  guard (ix.take 8 == selector && 12 ≤ ix.length && gov.signer && o.signer &&
    o.account.writable && record rt.env cfg 42 cfgTag &&
    record rt.env dom 82 LaneEndWire.domainTag && fresh m && sys.account.key == 0 && sys.executable)
  let (dst,bump) ← rt.find (marginSeeds o ix)
  guard (dst == m.account.key)
  return bump

def bothCalls (rt : Runtime) (ix : Bytes) (accounts : List Raw) (funds : List Nat) :
    Option (UInt8 × UInt8) := do
  let mb ← firstCall rt ix accounts funds
  let _::_::_::_::_::reg::_ := accounts | none
  let _::balance::_::_::_::0::_ := funds | none
  guard (rent rt 1698 ≤ balance && fresh reg)
  let (dst,rb) ← rt.find (registrationSeeds ix)
  guard (dst == reg.account.key)
  return (mb,rb)

def attempts (rt : Runtime) (ix : Bytes) (accounts : List Raw) (funds : List Nat) : List (Nat × Nat) :=
  if (bothCalls rt ix accounts funds).isSome then [(4,1698),(5,215)]
  else if (firstCall rt ix accounts funds).isSome then [(4,1698)] else []

def domain (rt : Runtime) (dom : Raw) :=
  rt.env.address [[100,111,109,97,105,110],part dom.data 10 2,[byte dom 9]] ==
    some dom.account.key && byte dom 8 == 7

def funded (rt : Runtime) (balance : Nat) :=
  decide (cost rt ≤ balance ∧ (balance = cost rt ∨ cost rt + rent rt 0 ≤ balance))

def run (rt : Runtime) (ix : Bytes) (accounts : List Raw) (funds : List Nat) :
    Option (List Raw × List Nat) := do
  let [gov,o,cfg,dom,m,r,producer,code,sys] := accounts | none
  let [g,balance,c,d,0,0,p,z,s] := funds | none
  let (mb,rb) ← bothCalls rt ix accounts funds
  guard (44 ≤ ix.length && permission rt.env gov cfg && domain rt dom &&
    funded rt balance && (ProducerRule.check producer code (FundReportInput.key32 ix 12)).isNone)
  let margin := allocated rt m (marginData dom o ix mb)
  let reg := allocated rt r (registrationData dom o m producer code ix rb)
  return ([gov,o,cfg,dom,margin,reg,producer,code,sys],
    [g,balance-cost rt,c,d,rent rt 1698,rent rt 215,p,z,s])

end Program.ProducerRegistration
