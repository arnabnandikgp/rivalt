import BankMarkChain

namespace Program.BankFinalize
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents BankWire BankTable BankAuthority FundFinalAdmission FundFinalRoute
variable {s t u v : SvmState} {p q len size : Ptr} {xs ys : List SerializedAccSpec}
    {e e' : Env} {lookup lookup' : Derive} {keys keys' : Nat → Key}
    {out : FundingWire.Final} {r : Raw}

def rows (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) : Rows :=
  ⟨row s p xs 0,row s p xs 1,row s p xs 2,row s p xs 3,row s p xs 4⟩

structure Input (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (e : Env) (width : Ptr := 16) : Prop where
  table : Table s p xs width
  count : xs.length = 5
  receiver : BankWire.program s p xs width = e.runtime.clearing
  selector : (message s p xs width).take 8 = tag
  domain : Data xs 0 82
  market : Data xs 1 83
  risk : Data xs 2 243
  funding : Data xs 3 283
  accumulator : Data xs 4 150
  room : 808 ≤ s.stackSp.toNat
  aligned : s.stackSp.toNat % 8 = 0
  slot : s.slot.toNat = e.clock.slot
  now : s.unixTimestamp.toBitVec.toInt = e.clock.time
  address : Responses s (slots p xs width) e (rows s p xs)

section
variable {width : Ptr} (h : Input s p xs e width)
include h

theorem images : Images s (slots p xs width) e (rows s p xs) := by
  have data := (BankLayout.instruction h.table.wire h.table.below).2.2
  rw [h.receiver] at data
  exact ⟨data,image h.table h.domain,image h.table h.market,image h.table h.risk,
    image h.table h.funding,image h.table h.accumulator,BankTable.size.trans h.domain.width,
    BankTable.size.trans h.market.width,BankTable.size.trans h.risk.width,
    BankTable.size.trans h.funding.width,BankTable.size.trans h.accumulator.width⟩

end

variable (h : Input s p xs e)
include h

theorem linked (cfg : FundConfig.Valid (row s p xs 3)) :
    FundFinalInput.Linked s p xs (slots p xs) e (rows s p xs) (message s p xs 16) := by
  have tab := h.table
  have ix := BankLayout.instruction tab.wire tab.below
  exact ⟨tab.wire,h.count,rfl,h.selector,BankWire.length ..,ix.2.1,ix.1,cfg,images h,
    h.address,h.room,tab.below,h.aligned,h.slot,h.now,BankTable.next tab h.risk h.funding.index,
    BankTable.next tab h.funding h.accumulator.index⟩

end Program.BankFinalize
