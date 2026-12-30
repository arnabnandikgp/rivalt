import BankWithdrawalTable

namespace Program.BankWithdrawalBook
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open Governance BankTable BankObserved GovernInput CashAccountsRead CashDecoded
variable {s t u post : SvmState} {p len code : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {keys : Nat → Key} {i j k used : Nat} {w : Bool} {x : Slots} {y : Rows}

open BankCashWire
variable {n cursor : Ptr}
open BankCashShape BankCashView
open CashEntry CashPlan
variable {b : Balances}
open BankCashAdmission CashEffects
open BankCashTerms
open CashRoute
variable {a : Raw} {count : Ptr}
variable {z : UInt8} {m : Nat}
open BankWithdrawalCursor
open BankCashMarkers
open scoped Classical
open CollectSearch
variable {bs : List Raw}
open BankWithdrawalTable
variable {e : Governance.Env} {dir : RiskWire.Directory} {map : Nat → RiskWire.Keys}

def book (s t : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Governance.Env) (dir : RiskWire.Directory) (map : Nat → RiskWire.Keys) : CollectRows.Book :=
  let y := dataRows s p xs
  ⟨CollectAllocate.base t,AccountView.dataPtr (layout p xs len).m,e,context y,y.m,tailRows s p xs,dir,map⟩

theorem inputs (h : Profile s p xs len e.runtime keys true) (valid : Witness xs)
    (fit : 9 ≤ xs.length ∧ xs.length ≤ 73)
    (slot : s.slot.toNat = e.clock.slot) (time : s.unixTimestamp.toBitVec.toInt = e.clock.time)
    (space : 424 + 1440 + 304 * 16 ≤ s.stackSp.toNat)
    (pre : inspect (layout p xs len) s = .ok () t) :
    CollectBoot.Inputs t (layout p xs len) (book s t p xs len e dir map) (UInt64.ofNat xs.length) := by
  have sh := checked h.wire (by omega) fit.1 pre
  have check := admission h fit.1 sh
  have im := linked h fit.1 sh
  have cap : Wire.read (dataRows s p xs).m.data 150 4 ≤ 16 :=
    (check.iff.mp ⟨_,pre⟩).2.2.1.2.2.2.2.2.2.2.1
  have f := check.frame t pre
  have high : Frame (CollectTable.input s) (CollectTable.input t) 0 :=
    ⟨rfl,fun j ge => f.keep _ (Nat.le_trans h.wire.low ge),f.trace⟩
  have pid := (BankLayout.instruction (BankWithdrawalSlot.input h.wire) (Nat.le_refl _)).2.2
  change Address.Stored _ _ (BankWire.program s p xs len) at pid
  rw [h.id] at pid
  have d := BankWithdrawalSlot.image h.wire (i := 1) (by omega) sh.domain.original
    (h.passive sh 1 (by decide))
  have level := f.level
  have aligned := h.aligned
  have low : s.stackSp.toNat ≤ 0x400000000 := h.wire.low
  have clock := f.trace
  simp only [traceOf,Prod.mk.injEq] at clock
  have highMargin := (BankWithdrawalSlot.image h.wire (i := 2) (by omega) sh.margin.original
    (h.passive sh 2 (by decide))).above
  have ok : (tailRows s p xs).length = xs.length-9 := BankWithdrawalTable.length
  refine ⟨rfl,rfl,keyAfter pid high,keyAfter d.info.address high,(after im.m f).bytes,
    im.ms,highMargin,cap,by rw [clock.2.1];exact slot,by rw [clock.1];exact time,?_,
    BankWithdrawalTable.nodup valid h.canonical (i := 9) (m := xs.length-9) (by omega),?_,?_,?_,?_,?_⟩
  · change (UInt64.ofNat xs.length).toNat = 9+(tailRows s p xs).length
    rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt h.wire.wire.lenLt64];omega
  · change (tailRows s p xs).length ≤ 64;omega
  · have idx : 8 < xs.length := by omega
    have orig := sh.token.program
    refine ⟨_,BankWithdrawalSlot.entry h.wire idx orig f,?_⟩
    change CollectTable.Table t (CollectSearch.following (accPtr p xs 8) _) _
    rw [BankWithdrawalSlot.following h.wire idx orig f]
    exact table h.wire valid f (i := 9) (m := xs.length-9) (by decide) (by omega)
  · change 1440+304*Wire.read (dataRows s p xs).m.data 150 4 ≤ t.stackSp.toNat;omega
  · omega
  · omega

end Program.BankWithdrawalBook
