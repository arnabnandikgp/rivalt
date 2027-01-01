import SweepFeesInput
import SweepFeesEffect

namespace Program.SweepFeesLayout
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open SweepFeesRule
variable {s t u v w : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {b : Bundle}
open SweepFeesWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {q : Slots}
open GovernInput (Frame keyAfter)
open BankSlot (Slot)
open StartInput (Input)
open BankTable (descriptor member)
open SweepFeesInit (Images identify)
open SweepFeesWire (witnesses init)
variable {i j m : Nat} {r : Row}
open SweepFeesInput (slot)
open LeanSVM.Verify.CpiInvokeAuto
open TopUpInsuranceInput (views)
open SweepFeesPay (Space)
open SweepFeesSettle (Launch)

variable (h : Input s p len xs rt b.list) (d : distinct b = true)
include h d

theorem gap (lt : i < j) (bound : j < 15) :
    (dataPtr (accPtr p xs i)).toNat+165 ≤ (dataPtr (accPtr p xs j)).toNat := by
  have count := SweepFeesInput.count h
  have o := (SweepFeesAlias.distinct h).mp d
  have first := (BankFundSpace.slot h.bank (i:=i) (by omega) (o i (by omega))).data
  have last := (BankFundSpace.slot h.bank (i:=j) (by omega) (o j bound)).data
  have prev := BankFundSpace.prior h.bank lt (by omega) (o i (by omega))
  omega

theorem ordered (lt : i < j) (bound : j < 15) (eq : b.list[i]? = some r) :
    (dataPtr (accPtr p xs i)).toNat+r.raw.data.length ≤ (keyPtr (accPtr p xs j)).toNat ∧
    (dataPtr (accPtr p xs i)).toNat+r.raw.data.length ≤ (dataPtr (accPtr p xs j)).toNat := by
  have count := SweepFeesInput.count h
  have o := (SweepFeesAlias.distinct h).mp d
  have first := (BankSpan.bounds h.bank.wire (member (i:=i) (by omega)) (o i (by omega))).limit
  have last := BankFundSpace.slot h.bank (i:=j) (by omega) (o j bound)
  have prev := BankFundSpace.monotone h.bank (i:=i+1) (j:=j) lt (by omega)
  rw [(slot h (i:=i) (by omega) (o i (by omega)) eq).2,last.key,last.data]
  omega

theorem space : Space (slots p len xs) b := by
  have count := SweepFeesInput.count h
  have o := (SweepFeesAlias.distinct h).mp d
  have before (i : Nat) (lt : i < 15) :=
    (BankSpan.before (BankSpan.bounds h.bank.wire (member (i:=i) (by omega)) (o i lt))).1
  have window (i : Nat) (bound : i < 15) : AccWindow (accPtr p xs i) := by
    obtain ⟨_,lo,_,_,hi⟩ := BankLayout.slot h.bank.wire (member (i:=i) (by omega)) (o i bound)
    exact AccWindow.of_inAccMem88 ⟨Nat.le_trans (show STACK_MEM_HI.toNat ≤ ACC_MEM_LO.toNat by decide) lo,
      by omega⟩
  have sep (i j : Nat) (lt : i < j) (bound : j < 15) :
      (dataPtr (accPtr p xs i)).toNat+59 ≤ (dataPtr (accPtr p xs j)).toNat := by
    have := gap h d lt bound
    omega
  refine ⟨?_,(ordered h d (i:=1) (j:=2) (r:=b.m) (by decide) (by decide) rfl).2,
    (ordered h d (i:=2) (j:=5) (r:=b.i) (by decide) (by decide) rfl).1,before 5 (by decide),
    gap h d (i:=5) (j:=6) (by decide) (by decide),
    (ordered h d (i:=6) (j:=8) (r:=b.l) (by decide) (by decide) rfl).1,before 8 (by decide),
    gap h d (i:=8) (j:=9) (by decide) (by decide),
    (ordered h d (i:=9) (j:=11) (r:=b.f) (by decide) (by decide) rfl).2,
    sep 11 12 (by decide) (by decide),sep 12 13 (by decide) (by decide),
    sep 13 14 (by decide) (by decide),?_⟩
  · have a := before 0 (by decide)
    have k := gap h d (i:=0) (j:=1) (by decide) (by decide)
    simp only [slots];omega
  · intro x mem
    simp only [CashPacket.views,views,SweepFeesWire.Slots.ins,slots,List.mem_cons,
      List.not_mem_nil,or_false] at mem
    rcases mem with rfl|rfl|rfl|rfl <;> exact window _ (by decide)

theorem launch (room : 1936 ≤ s.stackSp.toNat) (hi : s.stackSp.toNat ≤ STACK_MEM_HI.toNat)
    (f : Frame s t 1224) : Launch t (slots p len xs) b := by
  have o := (SweepFeesAlias.distinct h).mp d
  have sp := space h d
  have im := SweepFeesInput.images h (fun i lt => o i (by omega))
  have low := im.parents.low
  have level := f.level
  have src {k : Ptr} {r : Raw} {n : Ptr} (y : Slot s k r n) :
      FundBuffer.Source t (dataPtr k) r.data :=
    ⟨OwnerScratch.keepInput y.data (Nat.le_trans low y.high) (GovernInput.below f),
      Nat.le_trans (by omega) (Nat.le_trans low y.high)⟩
  have mark := keyAfter im.parents.domain.info.address f
  have c (i : Nat) (r : Row) (lt : i < 15) (eq : b.list[i]? = some r) :=
    (src (slot h lt (o _ lt) eq).1).image
  exact ⟨⟨⟨⟨mark.bytes,mark.above⟩,src im.parents.market,src im.f⟩,
      src im.l,src im.parents.ins,src im.tokens.vault,src im.tokens.source,by omega⟩,
    ⟨src im.parents.domain,⟨keyAfter im.tokens.token.info.address f,
      keyAfter im.tokens.source.info.address f,keyAfter im.tokens.mint.info.address f,
      keyAfter im.tokens.vault.info.address f,keyAfter im.x.info.address f,rfl⟩,sp.live,by omega,by omega⟩,
    ⟨c 11 b.c0 (by decide) rfl,c 12 b.c1 (by decide) rfl,c 13 b.c2 (by decide) rfl,
      c 14 b.c3 (by decide) rfl⟩,sp,by omega⟩

end Program.SweepFeesLayout
