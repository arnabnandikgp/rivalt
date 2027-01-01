import DirectOrderConfirm

namespace Program.DirectOrderRights
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectSequence (refused)
open PlaceShape (bit)
open DirectOrder (menu unwind explicit)
variable {s u : SvmState} {p len tag height kind m q : Ptr} {msg ix : Bytes}
variable {restricted buy : Bool} {ma : Raw}
open DirectOrderFill (cap confirm)
open DirectOrderMenu (start)
variable {i a b c x y z sa mb actor r d gen slot now : Ptr}
variable {signing market record risk : Raw} {who : Key}

open DirectOrderConfirm (Permitted)
open DirectOrderMargin (Limited)
open DirectOrderReduction (after)
open FillFee (charge proceeds)
open RouteAccepted (Images)

def Strict (ix : Bytes) (q : Ptr) :=
  let qty := Wire.read ix 40 8
  let next := after q.toBitVec.toInt (bit ix 39 == 1) qty
  next.natAbs + qty = q.toBitVec.toInt.natAbs ∧ next.natAbs < q.toBitVec.toInt.natAbs ∧
  (next = 0 ↔ qty = q.toBitVec.toInt.natAbs) ∧
  (next ≠ 0 → (next < 0 ↔ q.toBitVec.toInt < 0))

def Unwind (ix : Bytes) (ma : Raw) (who : Key) (now q a b c : Ptr) :=
  byte ma 79 = 1 ∧
  (who = key ma 42 ∨ who = key ma 109 ∧ (byte ma 149 &&& 8) ≠ 0 ∧
    now.toBitVec.toInt < (word ma 141).toBitVec.toInt) ∧
  FillSplitRead.matchesAt ix true a b c ∧ Strict ix q

def Priced (ix : Bytes) (x y z : Ptr) :=
  let total := x.toNat+y.toNat+z.toNat
  let buy := bit ix 39 == 1
  0 < total ∧ total ≤ 10^15 ∧
  (FillAmount.gross x y z).toNat = total ∧
  (FillAmount.fee (FillAmount.gross x y z)).toNat = charge total ∧
  0 < charge total ∧ charge total ≤ Wire.read ix 56 8 ∧
  (FillAmount.net buy (FillAmount.gross x y z)).toNat = proceeds buy total ∧
  (if buy then proceeds buy total ≤ Wire.read ix 48 8 else Wire.read ix 48 8 ≤ proceeds buy total)

variable (ok : Permitted msg height signing market ma record risk who gen slot now q
  restricted i a b c x y z)
include ok

theorem progress (active : Limited ma (PlaceTerms.word msg 0) restricted) :
    Strict (msg.drop 8) q := by
  exact DirectOrderReduction.progress (ok.2.1.2.2 active) ok.2.2.1.2.2.2.2.1

theorem consent (tag : PlaceTerms.word msg 0 = unwind) :
    Unwind (msg.drop 8) ma who now q a b c := by
  have kind := ok.2.1.1
  rw [ite_eq_left tag] at kind
  have auth := ok.2.2.1.2.1.2.1
  unfold RouteRule.Authority at auth
  rw [ite_eq_left kind] at auth
  have split := ok.2.2.1.2.2.2.1
  rw [tag,show explicit unwind = true by decide] at split
  exact ⟨kind,auth,split,progress ok (.inl tag)⟩

theorem charged : Priced (msg.drop 8) x y z := by
  obtain ⟨pos,_,qty,_,one,two,three,bound,feeCap,cap⟩ := ok.2.2.1.2.2.2.2
  have gp : 0 < x.toNat+y.toNat+z.toNat := by omega
  have g := FillVolume.sum (a:=x) (b:=y) (c:=z) (by omega)
  have lo : (FillAmount.gross x y z).toNat ≤ 10^15 := by omega
  have paid := FillFee.exact lo
  have total := FillFee.netValue (buy:=bit (msg.drop 8) 39 == 1) lo
  rw [g] at paid total
  have rounded := FillFee.rounded (x.toNat+y.toNat+z.toNat)
  exact ⟨gp,bound,g,paid,by omega,feeCap,total,cap⟩

theorem indexed (tag : PlaceTerms.word msg 0 = menu) {j : Ptr}
    (other : DirectOrderRow.Chosen ((msg.drop 8).drop (start (msg.drop 8))) j a b c) : i = j :=
  DirectOrderRow.unique (ok.1.2.2 tag) (ok.2.2.2 tag).1 other

omit ok in
theorem refused (im : BytesAt s p msg) (size : len.toNat = msg.length)
    (images : Images s sa mb actor m r d signing market ma record risk who)
    (lenMa : ma.data.length = 1698) :
    let step := confirm p len height sa mb actor m r d gen slot now q restricted i a b c x y z s
    (∃ code u, step = .err code u ∧ OwnerReceipt.visible s step = s) ↔
      ¬ Permitted msg height signing market ma record risk who gen slot now q restricted i a b c x y z := by
  dsimp only
  constructor
  · rintro ⟨code,u,h,_⟩ good
    have success := (DirectOrderConfirm.complete im size images lenMa).mpr ⟨good,rfl⟩
    rw [h] at success
    contradiction
  · intro bad
    cases op : confirm p len height sa mb actor m r d gen slot now q restricted i a b c x y z s with
    | err code u => exact ⟨code,u,rfl,rfl⟩
    | ok val u =>
      cases val
      exact False.elim (bad ((DirectOrderConfirm.complete im size images lenMa).mp op).1)

end Program.DirectOrderRights
