import CohortCloseCreateFirst
import MarketReservesAccount

namespace Program.CohortCloseCreateRule
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OrderRule (Row)
open OwnerScratch (pair)
open BankSetupSearch (base)
open CreateBank (funds)
open MarketReservesRule (vacant price)
open MarketReservesPay (Allocated)
open CohortCloseCreate (frozen settlement first)
open CohortCloseCreateSeeds (progressArgs)

open MarketReservesSpace (Zone)
open MarketReservesFrame (Record)
open MarketReservesAccount (credit)
open BankSetupMap (Outside)

structure Slots where
  payer : Ptr
  d : Ptr
  receipt : Ptr
  progress : Ptr
  sys : Ptr
  pid : Ptr
  ix : Ptr

structure Roles where
  payer : Row
  d : Row
  receipt : Row
  progress : Row
  sys : Row

def receiptSeeds (b : Roles) (msg : Bytes) :=
  [Creation.seed "receipt",Governance.asBytes b.d.raw.account.key,(msg.drop 8).take 32,
    (msg.drop 51).take 1,(msg.drop 52).take 8,(msg.drop 60).take 8]

def progressSeeds (b : Roles) :=
  [Creation.seed "receipt_settle",Governance.asBytes b.receipt.raw.account.key]

def total (rt : StartRule.Runtime) (b : Roles) :=
  price rt b.receipt 370 + price rt b.progress 103

def Permit (rt : StartRule.Runtime) (msg : Bytes) (b : Roles) (rb gb : UInt8) :=
  rt.find (receiptSeeds b msg) = some (b.receipt.raw.account.key,rb) ∧
  rt.find (progressSeeds b) = some (b.progress.raw.account.key,gb) ∧
  vacant b.receipt ∧ vacant b.progress ∧ total rt b ≤ b.payer.funds.toNat

abbrev receipt (q : Slots) := frozen q.payer q.d q.receipt q.sys q.pid q.ix
abbrev progress (q : Slots) := settlement q.payer q.receipt q.progress q.sys q.pid
abbrev issue (q : Slots) := CohortCloseCreate.pair q.payer q.d q.receipt q.progress q.sys q.pid q.ix

def receiptHeader (rb : UInt8) := encode 8 0xce0df12a564da44a ++ [7,rb] ++ Creation.zeros 360
def progressHeader (gb : UInt8) := encode 8 0x261d9ad26fda9fd7 ++ [7,gb] ++ Creation.zeros 93

structure Layout (q : Slots) : Prop where
  payer : (q.payer+ABI.accLamportsOffset).toNat = q.payer.toNat + 72
  receipt : Zone q.receipt
  progress : Zone q.progress
  first : q.payer.toNat+88+10240 ≤ q.receipt.toNat
  second : q.receipt.toNat+88+10240 ≤ q.progress.toNat

/-- The second System input is required only after the first creation
succeeds. Both services refer to the original account identities. -/
structure Bank (s : SvmState) (q : Slots) (rt : StartRule.Runtime) (msg : Bytes) (b : Roles) : Prop where
  base : s.stackSp.toNat ≤ ACC_MEM_LO.toNat
  balance : funds s q.payer = b.payer.funds.toNat
  first : CohortCloseCreateFirst.Service s q.payer q.d q.receipt q.sys q.pid q.ix rt
    b.payer b.receipt b.sys (receiptSeeds b msg)
  second : ∀ rb u, receipt q s = .ok rb u →
    MarketReservesFind.Service u (progressArgs u q.receipt)
      q.payer q.progress q.sys q.pid q.pid 103 2 rt b.payer b.progress b.sys
      rt.env.program (progressSeeds b)

structure Paid (s u v : SvmState) (q : Slots) (rt : StartRule.Runtime) (b : Roles) : Prop where
  first : Allocated s u q.payer q.receipt q.pid 370 rt b.payer b.receipt rt.env.program
  second : Allocated u v q.payer q.progress q.pid 103 rt b.payer b.progress rt.env.program
  remaining : funds v q.payer = b.payer.funds.toNat - total rt b

abbrev Apart (q : Slots) (j : Ptr) :=
  Outside q.payer q.receipt 370 j ∧ Outside q.payer q.progress 103 j

structure Written (s t : SvmState) (q : Slots) (rt : StartRule.Runtime) (b : Roles)
    (rb gb : UInt8) : Prop where
  receipt : Record t q.receipt rt.env.program 370 (credit rt b.receipt 370) (receiptHeader rb)
  progress : Record t q.progress rt.env.program 103 (credit rt b.progress 103) (progressHeader gb)
  debit : funds t q.payer = b.payer.funds.toNat - total rt b
  frame : ∀ j, s.stackSp.toNat ≤ j.toNat → Apart q j → t.mem j = s.mem j
  stack : t.stackSp.toNat ≤ s.stackSp.toNat
  logs : t.logs = s.logs
  rent : t.rent = s.rent

end Program.CohortCloseCreateRule
