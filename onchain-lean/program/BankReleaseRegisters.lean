import BankReleaseFrame

namespace Program.BankReleaseRegisters
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open Governance BankTable BankObserved GovernInput CashAccountsRead CashDecoded
variable {s t u post : SvmState} {p len code : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {keys : Nat → Key} {i j k used : Nat} {w : Bool} {x : Slots} {y : Rows}

open BankReleaseWire BankReleaseTable BankReleasePrefix BankReleaseBoot BankReleaseSite
open BankReleasePrepare BankReleaseMember BankReleaseClass BankReleaseWitness BankReleaseCarry
open BankReleasePrevious BankReleaseAt BankReleaseSnapshot BankReleaseNewVisit BankReleaseArrive
open BankReleaseFunded TickMemberRead
open scoped Classical
variable {ctx left right : Ptr} {e : Governance.Env} {addr : RiskWire.Keys} {v : Portfolio.Row}
    {a : Accounts} {z fin : SvmState} {depth : Nat} {tail : List Raw} {visits : List Key}

open BankReleaseFrame
open WideMemory (value)
variable {lp : Ptr} {vault : Ptr}

structure Registers (fin : SvmState) (ctx : Ptr) (b : ReleaseRoute.Slots) (v : Portfolio.Row) : Prop where
  ptr : BankReleaseAllocate.Pointers fin ctx b
  cell : CollectProgress.SlotData fin (ctx+160) v
  sums : CollectAdmission.Totals fin ctx [v]
  prefixPaid : value fin (ctx+128) = 0
  charged : fin.readU64 (ctx+144) = 0

variable (h : RuntimePages s p xs len e keys addr)
    (start : Start s t u z fin p xs len ctx e keys addr v left right)
include h start

theorem retained (j : Ptr) (ge : ctx.toNat ≤ j.toNat)
    (region : j.toNat < ctx.toNat+32 ∨ (ctx.toNat+128 ≤ j.toNat ∧ j.toNat < ctx.toNat+160)) :
    fin.mem j = t.mem j := by
  have hi := BankReleaseOldView.top h.toPrevious start.pass.prep
  have row : (ctx+160).toNat = ctx.toNat+160 := u64_add_ofNat_toNat_noWrap (k := 160) (by omega)
  have low := start.pass.prep.step.site.view.lo
  have lev := start.pass.prep.initial.level
  exact ((kept h start).keep j (by omega) (by omega) (.inl (by omega))).trans
    (start.pass.prep.step.keep j (by rw [lev];omega) (by unfold inSpanNat;omega)
      (by omega) (by omega))

theorem registers : Registers fin ctx (layout p xs len) v := by
  have hi := BankReleaseOldView.top h.toPrevious start.pass.prep
  have low := start.pass.prep.step.site.view.lo
  have f := kept h start
  have op := start.pass.prep
  have ptr := op.initial.pointers
  have word (j : Ptr) (le : j.toNat ≤ 24 ∨ j.toNat = 144) :
      fin.readU64 (ctx+j) = t.readU64 (ctx+j) := by
    have pos : (ctx+j).toNat = ctx.toNat+j.toNat := u64_add_toNat_noWrap (by omega)
    exact MemBytes.readU64_of_mem_eq (by omega) (fun k a b =>
      retained h start k (by omega) (by omega))
  have pid := word 0 (by decide)
  rw [UInt64.add_zero] at pid
  have ticks : (ctx+128).toNat = ctx.toNat+128 := u64_add_ofNat_toNat_noWrap (k := 128) (by omega)
  refine ⟨⟨pid.trans ptr.program,(word 8 (by decide)).trans ptr.domain,
    (word 16 (by decide)).trans ptr.position⟩,
    row f low (by omega) op.step.data,totals f low (by omega) op.totals,?_,
    (word 144 (by decide)).trans op.initial.empty.charged⟩
  exact (WideMemory.unchanged (s := t) (by unfold WideMemory.Fits;omega)
    (fun j ge lt => retained h start j (by omega) (by omega))).trans op.initial.empty.prefixPaid

theorem original : BankTable.Table s p xs len :=
  ⟨h.wire.wire,h.wire.low,(BankAlias.distinct h.canonical).mpr start.ready.2.2.1⟩

theorem high : 0x400000000 ≤ (pp p xs).toNat ∧ 0x400000000 ≤ (recAt p xs).toNat := by
  have lo := start.ready.1.1
  have sh := start.ready.2.2.2.1
  have orig := (original h start).original
  exact ⟨(BankWithdrawalSlot.image h.wire (i := 3) (by omega) (orig _ (by omega))
      (h.passive sh 3 (by decide) (by decide))).above,
    (BankWithdrawalSlot.image h.wire (i := 5) (by omega) (orig _ (by omega))
      (h.passive sh 5 (by decide) (by decide))).above⟩

end Program.BankReleaseRegisters
