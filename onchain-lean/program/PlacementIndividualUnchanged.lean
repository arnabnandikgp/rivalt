import PlacementIndividualRated

namespace Program.PlacementIndividualUnchanged
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open AccountView (dataPtr)
open PlacementBankInput (slots rows)
open MakerClock (ptr)
open PlacementIndividualBank (book)
open PlacementIndividualSetup (state base)
open PlacementIndividualInputs (Prepared)
open PlacementIndividualRated (Reached raw)
open PlacementIndividualBookFinal (Final event)
variable {s t u v w z : SvmState} {p len height prior total j : Ptr}
    {xs : List SerializedAccSpec} {e : Governance.Env} {rt : StartRule.Runtime}
    {dir : RiskWire.Directory} {map : Nat → RiskWire.Keys} {bump : UInt8} {i : Nat}

def events (msg : Bytes) (y : PlacementBank.Rows) (prior total : Ptr) :=
  [event y.ma y.exec y.order msg y.actor.account.key prior total]

/-- Insertion can shift existing margin slots. The execution record
changes only in its sequence and order nonce words. -/
def Outside (p len : Ptr) (xs : List SerializedAccSpec) (j : Ptr) :=
  let x := slots p xs len
  ¬inSpanNat (dataPtr x.ma) 1698 j ∧
  (j.toNat < (dataPtr x.exec).toNat+108 ∨ (dataPtr x.exec).toNat+124 ≤ j.toNat) ∧
  ¬inSpanNat (dataPtr x.order) 390 j

variable (facts : Prepared s t z p len xs e rt dir map bump)
    (c : Reached s (state z p len xs (ptr t)) w v p len xs
      (book s p len (base z) xs e dir map) i)
    (final :
      let b := book s p len (base z) xs e dir map
      let x := slots p xs len
      let y := rows s p xs
      Final v u (dataPtr x.ma) (dataPtr x.exec) (dataPtr x.order) i y.ma y.exec y.order
        (raw b y) (BankWire.message s p xs len) rt y.actor.account.key prior total true)
include facts c

theorem level : v.stackSp.toNat ≤ s.stackSp.toNat := by
  have := facts.frame.level
  have := c.output.level
  have := c.frame.lower
  omega

theorem before (hi : s.stackSp.toNat ≤ j.toNat)
    (away : ¬inSpanNat (dataPtr (slots p xs len).ma) 1698 j) : v.mem j = s.mem j := by
  let b := book s p len (base z) xs e dir map
  have top : b.ctx.toNat+1144 = s.stackSp.toNat := facts.frame.level
  have pos := PlacementCrossFrame.pos (b:=b) facts.env.high
  have gap : j.toNat < b.p.toNat ∨ b.p.toNat+1698 ≤ j.toNat := by
    change ¬inSpanNat b.p 1698 j at away
    unfold inSpanNat at away
    omega
  have above : b.ctx.toNat+256 ≤ j.toNat := by omega
  have keep : v.mem j = w.mem j :=
    c.frame.keep j (show (b.ctx+160).toNat+96 ≤ j.toNat by omega)
  exact keep.trans ((c.output.keep j above gap).trans (facts.frame.keep j hi))

include final

theorem trace :
    traceOf u = traceOf (OwnerTriple.logged s
      (events (BankWire.message s p xs len) (rows s p xs) prior total)) :=
  final.trace.trans (OwnerEmit.loggedTrace _ (c.data.trace.trans facts.frame.trace))

theorem kept (hi : s.stackSp.toNat ≤ j.toNat) (free : Outside p len xs j) :
    u.mem j = s.mem j := by
  obtain ⟨ma,rec,order⟩ := free
  have room : PlacementMarketMove.Room (dataPtr (slots p xs len).ma) := facts.env.room
  have small := c.output.small
  have atSlot := room.pos i (Nat.le_of_lt small)
  have bound := level facts c
  refine (final.keep j (by omega) ?_ order).trans (before facts c hi ma)
  unfold PlacementIndividualBookFrame.Outside
  unfold inSpanNat at ma
  omega

theorem only (h : PlacementRawEntry.Runtime s p xs len e)
    (ready : PlacementBankStep.Ready s p xs len height e false) :
    BankRegion.Only s u p xs (fun n => n = 7 ∨ n = 8 ∨ n = 9) := by
  have fixed := PlacementRawEntry.input h ready.1
  have many := fixed.many
  have width : (BankTable.descriptor xs 9).dataLen.toNat = 390 :=
    (BankTable.size (s:=s) (p:=p) (xs:=xs) (i:=9)).symm.trans ready.2.2.2.2.2
  intro j hi outside
  have ma := outside 7 fixed.ma.index (.inl rfl)
  have record := outside 8 fixed.exec.index (.inr (.inl rfl))
  have order := outside 9 (by omega) (.inr (.inr rfl))
  rw [fixed.ma.width] at ma
  rw [fixed.exec.width] at record
  rw [width] at order
  apply kept facts c final hi
  refine ⟨ma,?_,order⟩
  change ¬inSpanNat (dataPtr (slots p xs len).exec) 124 j at record
  unfold inSpanNat at record
  omega

end Program.PlacementIndividualUnchanged
