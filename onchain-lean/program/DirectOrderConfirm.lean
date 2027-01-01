import DirectOrderMargin
import DirectOrderGross

namespace Program.DirectOrderConfirm
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open FillIntentRows (Shape)
open DirectOrder (menu explicit)
variable {s t u : SvmState} {p len tag height m q : Ptr} {msg ix : Bytes}
variable {restricted : Bool} {ma : Raw}
open DirectOrderFill (selected confirm)
open DirectOrderSignature (Input)
open DirectOrderMenu (Submitted)
variable {i a b c x y z sa mb actor r d gen slot now : Ptr}
variable {signing market record risk : Raw} {who : Key}

open DirectOrderMargin (Eligible)
open FillCheckRule (Terms)
open DirectOrderGross (Bound)
open RouteAccepted (Images)

def Permitted (msg : Bytes) (height : Ptr) (signing market ma record risk : Raw)
    (who : Key) (gen slot now q : Ptr) (restricted : Bool) (i a b c x y z : Ptr) :=
  let ix := msg.drop 8
  let tag := PlaceTerms.word msg 0
  Input msg height tag ∧ Eligible ix ma tag q restricted ∧
    Terms ix signing market ma record risk who gen slot now (explicit tag) a b c x y z ∧
    (tag = menu → Bound ix i a b c x y z)

theorem last (im : BytesAt s p ix) (size : len.toNat = ix.length) (shape : Shape ix)
    (table : tag = menu → Submitted ix)
    (images : Images s sa mb actor m r d signing market ma record risk who) :
    (do FillCheck.test p len sa mb actor m r d gen slot now (explicit tag) a b c x y z
        if tag == menu then selected p i a b c x y z) s = .ok () t ↔
      (Terms ix signing market ma record risk who gen slot now (explicit tag) a b c x y z ∧
        (tag = menu → Bound ix i a b c x y z)) ∧ t = s := by
  rw [bind_ok_iff,OwnerContext.one]
  constructor
  · rintro ⟨_,op,rest⟩
    obtain ⟨terms,rfl⟩ := (FillCheckRule.complete im size images).mp op
    by_cases h : tag = menu
    · rw [ite_eq_left (beq_iff_eq.mpr h),
        DirectOrderGross.complete im size shape (table h) terms.2.2.2.2] at rest
      exact ⟨⟨terms,fun _ => rest.1⟩,rest.2⟩
    · rw [ite_eq_right (mt beq_iff_eq.mp h),pure_ok_iff] at rest
      exact ⟨⟨terms,fun ht => False.elim (h ht)⟩,rest.2⟩
  · rintro ⟨⟨terms,price⟩,same⟩
    refine ⟨s,(FillCheckRule.complete im size images).mpr ⟨terms,rfl⟩,?_⟩
    by_cases h : tag = menu
    · rw [ite_eq_left (beq_iff_eq.mpr h),
        DirectOrderGross.complete im size shape (table h) terms.2.2.2.2]
      exact ⟨price h,same⟩
    · rw [ite_eq_right (mt beq_iff_eq.mp h),pure_ok_iff]
      exact ⟨rfl,same⟩

theorem complete (im : BytesAt s p msg) (size : len.toNat = msg.length)
    (images : Images s sa mb actor m r d signing market ma record risk who)
    (lenMa : ma.data.length = 1698) :
    confirm p len height sa mb actor m r d gen slot now q restricted i a b c x y z s = .ok () t ↔
      Permitted msg height signing market ma record risk who gen slot now q restricted i a b c x y z ∧
      t = s := by
  have run := fun (ok : Input msg height (PlaceTerms.word msg 0)) =>
    let args := RouteAccepted.part im 8 ok.1.1
    have wide : (len-8).toNat = (msg.drop 8).length := by
      rw [u64_sub_toNat_noWrap (by rw [size];exact ok.1.1),size,List.length_drop];rfl
    RestingRows.first
      (fun _ => DirectOrderMargin.complete (tag:=PlaceTerms.word msg 0) (q:=q)
        (restricted:=restricted) args ok.2.1 images.parent lenMa)
      (last (t:=t) (i:=i) (a:=a) (b:=b) (c:=c) (x:=x) (y:=y) (z:=z)
        (gen:=gen) (slot:=slot) (now:=now) args wide ok.2.1 ok.2.2 images)
  rw [confirm,bind_ok_iff]
  constructor
  · rintro ⟨k,u,op,rest⟩
    obtain ⟨input,same⟩ := (DirectOrderSignature.complete im size).mp op
    subst u
    have key := input.1.2.1
    subst k
    obtain ⟨good,post⟩ := (run input).mp rest
    exact ⟨⟨input,good⟩,post⟩
  · rintro ⟨⟨ok,pass⟩,same⟩
    exact ⟨_,s,(DirectOrderSignature.complete im size).mpr ⟨ok,rfl⟩,(run ok).mpr ⟨pass,same⟩⟩

end Program.DirectOrderConfirm
