import BackstopRegisterRule

namespace Program.BackstopRegisterPlan
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open BackstopRegisterRule
variable {s t u v w : SvmState} {p len pid ix tag size : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {f : Fixed} {k : Bumps}
variable {slot : Ptr} {ev : List Bytes}

abbrev Found (rt : Runtime) (msg : Bytes) (f : Fixed) (k : Bumps) :=
  rt.find (rootSeeds f msg) = some (f.root.raw.account.key,k.root) ∧
  rt.find (positionSeeds f) = some (f.pos.raw.account.key,k.pos) ∧
  rt.find (capSeeds f) = some (f.cap.raw.account.key,k.cap)

theorem hit : bumps rt msg f = some k ↔ Found rt msg f k := by
  simp only [bumps,Bind.bind,Option.bind_eq_some_iff,guard]
  constructor
  · rintro ⟨⟨r,rb⟩,hr,⟨p,pb⟩,hp,⟨c,cb⟩,hc,_,ok,done⟩
    simp only at ok
    split at ok
    · next eq =>
      obtain ⟨rfl,rfl,rfl⟩ := eq
      cases done
      exact ⟨hr,hp,hc⟩
    · contradiction
  · rintro ⟨hr,hp,hc⟩
    rw [hr,hp,hc]
    exact ⟨_,rfl,_,rfl,_,rfl,(),by simp,rfl⟩

set_option synthInstance.maxSize 512 in
theorem requested : attempt rt slot msg (f.list []) = some (out,ev) ↔
    approved rt msg f ∧ ∃ k, Found rt msg f k ∧
      (result rt msg f k).list [] = out ∧ logs slot msg f k = ev := by
  change (do
    guard (approved rt msg f)
    let offsets ← bumps rt msg f
    return ((result rt msg f offsets).list [],logs slot msg f offsets) :
      Option (List Row × List Bytes)) = some (out,ev) ↔ _
  simp only [Bind.bind,Option.bind_eq_some_iff,guard,hit]
  split
  · next yes => rw [and_iff_right yes];simp
  · next no => simp [no]

theorem shape (ok : attempt rt slot msg rows = some (out,ev)) :
    ∃ f, rows = Fixed.list f [] ∧ approved rt msg f ∧
      ∃ k, Found rt msg f k ∧ (result rt msg f k).list [] = out ∧ logs slot msg f k = ev := by
  match rows with
  | [g,o,c,d,m,b,a,r,p,h,z] =>
    let f : Fixed := ⟨g,o,c,d,m,b,a,r,p,h,z⟩
    exact ⟨f,rfl,(requested (f:=f)).mp ok⟩
  | [] | [_] | [_,_] | [_,_,_] | [_,_,_,_] | [_,_,_,_,_] | [_,_,_,_,_,_]
  | [_,_,_,_,_,_,_] | [_,_,_,_,_,_,_,_] | [_,_,_,_,_,_,_,_,_] | [_,_,_,_,_,_,_,_,_,_]
  | _::_::_::_::_::_::_::_::_::_::_::_::_ => simp [attempt] at ok

end Program.BackstopRegisterPlan
