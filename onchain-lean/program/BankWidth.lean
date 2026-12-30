import BankLinked

namespace Program.BankWidth
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open BankWire OwnerAdmission OwnerEntry
variable {s t : SvmState} {p len : Ptr} {a b d : SerializedAccSpec}
    {r : Runtime} {xs : List SerializedAccSpec} {i : Nat}

open OwnerContract

/-! A successful owner operation never changes an account's length
or metadata. Slot count and slot packing are separate obligations. -/
def Fixed (initial final : Raw) :=
  final.data.length = initial.data.length ∧ ∃ data, final = {initial with data}

theorem packed (m : Raw) (id : UInt32) (rev : UInt64)
    (size : m.data.length = 1698) (room : read m.data 150 4 < 16) :
    Fixed m {m with data := put (write64 m.data 101 rev) 150 (Membership.pack (Membership.insert (Membership.fresh id) (Membership.slots m)))} := by
  let ys := Membership.insert (Membership.fresh id) (Membership.slots m)
  have perm : ys.Perm (Membership.fresh id :: Membership.slots m) := Membership.retained _ _
  have bound := perm.length_eq
  simp only [List.length_cons,Membership.slots,List.length_map,List.length_range] at bound
  have widths : ∀ x ∈ ys, x.2.length = 96 := by
    intro x hx
    rcases List.mem_cons.mp (perm.mem_iff.mp hx) with rfl | hx
    · simp [Membership.fresh,width]
    · exact Membership.slotWidth m size (by omega) x hx
  have plen := Membership.packedSize ys widths
  have revWidth := length64 m.data 101 rev (by omega)
  exact ⟨(overwrite _ (Membership.pack ys) 150 (by rw [revWidth];omega)).1.trans revWidth,_,rfl⟩

theorem revised (m : Raw) (cash rev : UInt64) (size : m.data.length = 1698) :
    Fixed m {m with data := write64 (write64 m.data 83 cash) 101 rev} := by
  have len := length64 m.data 83 cash (by omega)
  exact ⟨(length64 _ 101 rev (by rw [len];omega)).trans len,_,rfl⟩

theorem outputs {o m c x y : Raw} {events : List Bytes} {now : RiskWire.Clock} {ix : Bytes}
    (rule : Contract r now ix [o,m,c] ([o,x,y],events)) : Fixed m x ∧ Fixed c y := by
  rcases rule with ⟨_,can,seq,_,eq⟩ | ⟨_,child,_,_,_,g,seq,_,_,eq⟩ |
    ⟨_,_,src,dst,_,_,_,l,t,k,j,_,_,_,eq⟩ | ⟨_,_,_,child,_,_,l,t,k,_,_,eq⟩
  · cases eq
    obtain ⟨active,_,_,_,_,_,_,_,_,_,_,room,_⟩ := can
    exact ⟨packed m _ seq active.2.2.2.1 room,⟨rfl,_,rfl⟩⟩
  · cases eq
    have ms := child.1.2.2.2.1
    have cs := child.2.2.2.2.2.1
    have mw := length64 m.data 101 seq (by omega)
    have cw := length64 c.data 129 g (by omega)
    exact ⟨⟨(overwrite _ _ 99 (by rw [mw,width];omega)).1.trans mw,_,rfl⟩,
      ⟨(overwrite _ [1] 44 (by rw [cw,cs];decide)).1.trans cw,_,rfl⟩⟩
  · cases eq
    exact ⟨revised _ _ _ src.2.2.2.1,revised _ _ _ dst.2.2.2.1⟩
  · cases eq
    have cs := child.2.2.2.2.2.1
    exact ⟨revised _ _ _ child.1.2.2.2.1,⟨length64 _ 45 _ (by omega),_,rfl⟩⟩

end Program.BankWidth
