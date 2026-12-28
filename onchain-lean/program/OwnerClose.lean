import OwnerDual

namespace Program.OwnerClose
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerDual OwnerEvents OwnerErrors

abbrev tag : Bytes := [59,143,135,241,48,167,78,170]

theorem flat {s : SvmState} {p : Ptr} {c : Raw}
    (im : BytesAt s p c.data) (size : c.data.length = 157) :
    Owner.clearLeg (p+53) s = if Venue.Owner.flat c then .ok () s else .err 6012 s := by
  have h := OwnerProof.clearLegOutcome (OwnerRead.leg im 53 (by omega))
  have eq := (OwnerContract.flat_iff c).trans (OwnerFrame.position c)
  split
  · exact h.1.mpr (eq.mp ‹_›)
  · exact h.2.mpr (mt eq.mpr ‹_›)

def rules (a c : Raw) : List OwnerFault.Rule :=
  [(word c 45 == 0,.custom 6012),(0 < read a.data 99 2,.custom 6010),
   ((Transfer.next (word c 129)).isSome,.custom 6010),OwnerFault.revision a]

def Outcome (s : SvmState) (m p : Ptr) (a c : Raw) (step : SvmStep Unit) : Prop :=
  observed step = traceOf s ∧ reason step = OwnerFault.first (rules a c) ∧
  match step with
  | .err _ _ => True
  | .ok _ post => ∃ u v, Venue.Owner.closeIsolated a c = some (u,v) ∧
      Both s post m p u.data v.data

def parent (a : Raw) (rev : UInt64) : Raw :=
  {a with data := put (write64 a.data 101 rev) 99 (encode 2 (read a.data 99 2 - 1))}

def child (c : Raw) (gen : UInt64) : Raw :=
  {c with data := put (write64 c.data 129 gen) 44 [1]}

theorem decremented {s : SvmState} {m p : Ptr} {a c : Raw}
    (im : Both s s m p a.data c.data)
    (ms : a.data.length = 1698) (cs : c.data.length = 157)
    (pos : 0 < read a.data 99 2) :
    let n := s.readU16 (m+99) - 1
    let t := (s.writeU16 (m+99) n).writeU8 (p+44) 1
    let x := put a.data 99 (encode 2 (read a.data 99 2 - 1))
    let y := put c.data 44 [1]
    Both s t m p x y ∧ x.length = 1698 ∧ y.length = 157 ∧
    t.readU64 (m+101) = word a 101 ∧ t.readU64 (p+129) = word c 129 := by
  have val : (s.readU16 (m+99)).toNat = read a.data 99 2 :=
    OwnerRead.read16 im.left 99 (by omega)
  have less : (s.readU16 (m+99)-1).toNat = read a.data 99 2 - 1 := by
    rw [UInt16.toNat_sub_of_le _ _ (UInt16.le_iff_toNat_le.mpr (by rw [val]; exact pos)),val]
    rfl
  have set := half im.left 99 (s.readU16 (m+99)-1) (by omega)
  rw [less] at set
  have fit : 99 + (encode 2 (read a.data 99 2 - 1)).length ≤ a.data.length := by rw [width]; omega
  have len := (overwrite _ _ _ fit).1
  have left := leftStep im set len
  have one : 44 + ([1] : Bytes).length ≤ c.data.length := by rw [cs]; decide
  have size := (overwrite _ _ _ one).1
  have both := rightStep left (StoreImage.byte left.right 44 1 one) size
  refine ⟨both,len.trans ms,size.trans cs,?_,?_⟩
  · exact UInt64.toNat_inj.mp ((OwnerImage.read64 both.left 101 (by omega)).trans
      ((disjointPut _ _ _ 101 8 fit (by rw [width];decide)).trans
       ((OwnerImage.read64 im.left 101 (by omega)).symm.trans
         (congrArg UInt64.toNat (OwnerRead.wordAt im.left 101 (by omega))))))
  · exact UInt64.toNat_inj.mp ((OwnerImage.read64 both.right 129 (by omega)).trans
      ((disjointPut _ _ _ 129 8 one (by decide)).trans
       ((OwnerImage.read64 im.right 129 (by omega)).symm.trans
         (congrArg UInt64.toNat (OwnerRead.wordAt im.right 129 (by omega))))))

theorem result {s : SvmState} {m p : Ptr} {a c : Raw}
    (im : Both s s m p a.data c.data)
    (ms : a.data.length = 1698) (cs : c.data.length = 157)
    (empty : Venue.Owner.flat c = true) :
    Outcome s m p a c (OwnerRoutes.retire m p s) := by
  have zero : s.readU64 (p+45) = word c 45 := OwnerRead.wordAt im.right 45 (by omega)
  have val : (s.readU16 (m+99)).toNat = read a.data 99 2 := OwnerRead.read16 im.left 99 (by omega)
  have pos : s.readU16 (m+99) > 0 ↔ 0 < read a.data 99 2 := by
    rw [gt_iff_lt,UInt16.lt_iff_toNat_lt,val]; rfl
  simp only [OwnerRoutes.retire,Bind.bind,SolanaM.bind,loadU64,rawLoadU64,loadU16,rawLoadU16,
    zero,SolanaM.require,beq_iff_eq]
  by_cases cash : word c 45 = 0
  case neg =>
    rw [ite_eq_right cash]
    simp [Outcome,observed,reason,rules,OwnerFault.first,cash,SolanaM.fail]
  simp only [cash,ite_true,SolanaM.pure,decide_eq_true_eq,pos]
  by_cases live : 0 < read a.data 99 2
  case neg =>
    simp [Outcome,observed,reason,rules,OwnerFault.first,cash,live,SolanaM.fail]
  let t := (s.writeU16 (m+99) (s.readU16 (m+99)-1)).writeU8 (p+44) 1
  obtain ⟨both,lx,ly,rev,gen⟩ := decremented im ms cs live
  simp only [live,ite_true,SolanaM.pure,storeU16,rawStoreU16,storeU8,rawStoreU8,OwnerProof.bumpStep,gen]
  cases g : Transfer.next (word c 129) with
  | none =>
    simp [Outcome,observed,reason,rules,OwnerFault.first,cash,live,g]
    rfl
  | some next =>
    have step := rightStep both (StoreImage.word both.right 129 next (by omega))
      (length64 _ _ _ (by omega))
    have same : (t.writeU64 (p+129) next).readU64 (m+101) = word a 101 :=
      (UInt64.toNat_inj.mp ((OwnerImage.read64 step.left 101 (by omega)).trans
        (OwnerImage.read64 both.left 101 (by omega)).symm)).trans rev
    change Outcome _ _ _ _ _ (match Transfer.next ((t.writeU64 (p+129) next).readU64 (m+101)) with
        | none => .err 6010 (t.writeU64 (p+129) next)
        | some v => .ok () ((t.writeU64 (p+129) next).writeU64 (m+101) v))
    rw [same]
    cases q : Transfer.next (word a 101) with
    | none =>
      simp [Outcome,observed,reason,rules,OwnerFault.first,cash,live,g,OwnerFault.revision,q,t]
      rfl
    | some seq =>
      have done := leftStep step (StoreImage.word step.left 101 seq (by omega))
        (length64 _ _ _ (by omega))
      refine ⟨rfl,?_,parent a seq,child c next,?_,?_⟩
      · simp [reason,rules,OwnerFault.first,cash,live,g,OwnerFault.revision,q]
      · simp [Venue.Owner.closeIsolated,cash,empty,live,g,q,guard,parent,child]
      · unfold write64 at done
        rw [reversePut a.data _ _ 99 101 (by rw [width]; decide) (by rw [width]; omega),
          reversePut c.data _ _ 44 129 (by decide) (by rw [width];omega)] at done
        exact done

end Program.OwnerClose
