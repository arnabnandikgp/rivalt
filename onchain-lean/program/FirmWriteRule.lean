import FirmReplace

namespace Program.FirmWriteRule
open Venue Wire
open CashAccounts CashWire FirmRule
open MakerExitRequest (idBytes registrationSeeds)
open Governance (asBytes)

def publishTag : Bytes := [180,75,53,40,29,8,179,121]
def enrollTag : Bytes := [131,92,114,65,7,183,62,94]
def laneTag : Bytes := [0,192,181,94,74,132,164,112]
def cfgTag : Bytes := [45,39,101,43,115,72,131,40]

def laneSeeds (reg cap : Raw) : List Bytes :=
  [[109,97,107,101,114,95,99,97,112],idBytes reg,(cap.data.drop 42).take 4,[0,0],[byte cap 9]]

def firmSeeds (cap : Raw) : List Bytes := [[102,105,114,109],asBytes cap.account.key]

def record (e : Env) (a : Raw) (size : Nat) (disc : Bytes) :=
  a.account.program == e.clearing && a.data.length == size && a.data.take 8 == disc

def registered (e : Env) (o reg cap : Raw) :=
  e.address (registrationSeeds reg) == some reg.account.key &&
    key reg 46 == o.account.key && byte reg 8 == 7 && byte reg 214 == 1 &&
    e.address (laneSeeds reg cap) == some cap.account.key &&
    key cap 10 == reg.account.key && byte cap 8 == 7 && byte cap 190 == 1

def records (e : Env) (reg cap : Raw) :=
  record e reg 215 MakerExitRule.tag && record e cap 191 laneTag

def publish (e : Env) (ix : Bytes) (accounts : List Raw) : Option (List Raw) := do
  let [o,reg,cap,book] := accounts | none
  guard (ix.take 8 == publishTag && 16 ≤ ix.length && records e reg cap &&
    registered e o reg cap && authorized e o book &&
    key book 10 == cap.account.key && key book 42 == o.account.key)
  let out ← FirmReplace.replace e book (ix.drop 16) (value ix 8) (word cap 158)
  return [o,reg,cap,out]

structure Runtime where
  env : Env
  find : List Bytes → Option (Key × UInt8)
  rate : Nat

def rent (rt : Runtime) := 1878*rt.rate

def prepare (rt : Runtime) (accounts : List Raw) (funds : List Nat) : Option UInt8 := do
  let gov::o::cfg::reg::cap::book::sys::_ := accounts | none
  let _::_::_::_::_::0::_::_ := funds | none
  guard (gov.signer && o.signer && o.account.writable && record rt.env cfg 42 cfgTag &&
    records rt.env reg cap && MakerInitRule.fresh book && sys.account.key == 0 && sys.executable)
  let (k,bump) ← rt.find (firmSeeds cap)
  guard (k == book.account.key)
  return bump

def permission (e : Env) (gov cfg : Raw) :=
  e.address [[99,102,103],[byte cfg 9]] == some cfg.account.key &&
    key cfg 10 == gov.account.key && byte cfg 8 == 7

def blank (e : Env) (o cap book : Raw) (bump : UInt8) :=
  {book with account := {book.account with program := e.clearing}
             data := tag ++ [7,bump] ++ asBytes cap.account.key ++
               asBytes o.account.key ++ List.replicate 1676 0}

def enroll (rt : Runtime) (ix : Bytes) (accounts : List Raw) (funds : List Nat) :
    Option (List Raw × List Nat) := do
  let [gov,o,cfg,reg,cap,book,sys] := accounts | none
  let [g,balance,c,r,l,0,s] := funds | none
  let bump ← prepare rt accounts funds
  guard (ix.take 8 == enrollTag && permission rt.env gov cfg && registered rt.env o reg cap &&
    rent rt ≤ balance && (balance == rent rt || rent rt + 128*rt.rate ≤ balance))
  let out ← FirmReplace.replace rt.env (blank rt.env o cap book bump) (ix.drop 8) 0 (word cap 158)
  return ([gov,o,cfg,reg,cap,out,sys],[g,balance-rent rt,c,r,l,rent rt,s])

end Program.FirmWriteRule
