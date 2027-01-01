import CohortCloseSpace

namespace Program.CohortClosePreserve
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open CohortCloseRule
open CohortCloseWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {s t u v w : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows tail out : List Row} {b : Bundle} {q : Slots}

open CohortCloseSpace (Space)
open CohortCloseView (View)
open CohortCloseCreateRule (Written Apart)
open JournalOpenSpace (Between Parent)
variable {rb gb : UInt8} {a : Row}

theorem beyond (space : Space q b) (high : q.g.toNat + 88 + 10240 ≤ p.toNat) : Apart q.posts p := by
  have pay : (q.payer+ABI.accLamportsOffset).toNat = q.payer.toNat + 72 := space.posts.payer
  have prev : q.payer.toNat+88+10240 ≤ q.r.toNat := space.posts.first
  have second : q.r.toNat+88+10240 ≤ q.g.toNat := space.posts.second
  have r : (ownerPtr q.r).toNat = q.r.toNat+40 := space.posts.receipt.owner
  have g : (ownerPtr q.g).toNat = q.g.toNat+40 := space.posts.progress.owner
  simp only [Apart,Slots.posts,BankSetupMap.Outside,inSpanNat,
    show (370:Ptr).toNat = 370 by rfl,show (103:Ptr).toNat = 103 by rfl]
  omega

theorem within (space : Space q b) (lo : (q.payer+ABI.accLamportsOffset).toNat+8 ≤ p.toNat)
    (hi : p.toNat < (ownerPtr q.r).toNat) : Apart q.posts p := by
  have second : q.r.toNat+88+10240 ≤ q.g.toNat := space.posts.second
  have r : (ownerPtr q.r).toNat = q.r.toNat+40 := space.posts.receipt.owner
  have g : (ownerPtr q.g).toNat = q.g.toNat+40 := space.posts.progress.owner
  simp only [Apart,Slots.posts,BankSetupMap.Outside,inSpanNat]
  omega

variable (space : Space q b) (post : Written s t q.posts rt b.posts rb gb)
include space post

theorem parent (im : Parent s p a) (fit : Between q.payer p q.r a) : Parent t p a := by
  obtain ⟨left,mid,right⟩ := fit
  have above := im.key.above
  have high := im.above
  refine ⟨⟨Nat.le_trans post.stack above,FundEvent.move im.key.bytes ?_⟩,
    FundEvent.move im.bytes ?_,Nat.le_trans post.stack high⟩
  · intro j lo hi
    rw [Wire.width] at hi
    exact post.frame _ (by omega) (within space (by omega) (by omega))
  · intro j lo hi
    exact post.frame _ (by omega) (within space (by omega) (by omega))

theorem retained (im : View s q msg b) : View t q msg b := by
  have ix : BytesAt t q.ix msg :=
    FundEvent.move im.data.ix fun j lo _ =>
      post.frame _ (Nat.le_trans im.data.above lo) (beyond space (Nat.le_trans space.endAt lo))
  exact ⟨⟨Nat.le_trans post.stack im.data.above,ix,
    parent space post im.data.d space.d,
    parent space post im.data.m space.m,
    parent space post im.data.st space.st,
    parent space post im.data.risk space.risk,
    parent space post im.data.ma space.ma,
    parent space post im.data.ip space.ip,
    parent space post im.data.layout space.ly,
    parent space post im.data.r space.ex,
    parent space post im.data.i space.i,
    parent space post im.data.mint space.mint,
    parent space post im.data.a space.a,
    parent space post im.data.v space.v,
    parent space post im.data.l space.l,
    parent space post im.data.x space.x,
    parent space post im.data.w space.w,
    parent space post im.data.pool space.pool,
    parent space post im.data.j space.j,
    parent space post im.data.e space.risk,
    parent space post im.data.tok space.tok⟩,
    parent space post im.capacity space.c⟩

end Program.CohortClosePreserve
