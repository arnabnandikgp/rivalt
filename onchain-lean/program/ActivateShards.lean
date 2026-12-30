import ActivateTransition

namespace Program.ActivateShards
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage

/-! The mask represents the four distinct, authenticated counters.
A witness for each shard in exactly four slots uses every slot. -/

def Good (e : Env) (m a : Raw) :=
  (byte a 10).toNat < 4 ∧ Activation.counter e m a (byte a 10) = true

def bit (a : Raw) := (1:UInt64) <<< (byte a 10).toUInt64

theorem allUsed {α : Type} {a b c d p q r s : α}
    (hp : p ∈ [a,b,c,d]) (hq : q ∈ [a,b,c,d]) (hr : r ∈ [a,b,c,d]) (hs : s ∈ [a,b,c,d])
    (diff : [p,q,r,s].Nodup) : ∀ x ∈ [a,b,c,d], x ∈ [p,q,r,s] := by
  simp only [List.mem_cons,List.not_mem_nil,or_false,List.nodup_cons] at *
  grind

theorem valid {e : Env} {m a : Raw} {i : Nat} (fit : i < 4)
    (h : Activation.counter e m a (UInt8.ofNat i)) :
    Good e m a ∧ (byte a 10).toNat = i := by
  have id : byte a 10 = UInt8.ofNat i := by
    simp only [Activation.counter,Bool.and_eq_true,beq_iff_eq] at h
    exact h.1.1.2
  simp only [Good,id,h,UInt8.toNat_ofNat',Nat.mod_eq_of_lt (by omega : i < 256),fit,and_self]

theorem allGood {e : Env} {m a b c d : Raw} (h : Activation.counters e m [a,b,c,d]) :
    ∀ x ∈ [a,b,c,d], Good e m x := by
  have cover := ((Activation.counterSet ..).mp h).2.2
  obtain ⟨p,hp,p0⟩ := cover 0 (by decide)
  obtain ⟨q,hq,q1⟩ := cover 1 (by decide)
  obtain ⟨r,hr,r2⟩ := cover 2 (by decide)
  obtain ⟨s,hs,s3⟩ := cover 3 (by decide)
  obtain ⟨gp,ep⟩ := valid (by decide) p0
  obtain ⟨gq,eq⟩ := valid (by decide) q1
  obtain ⟨gr,er⟩ := valid (by decide) r2
  obtain ⟨gs,es⟩ := valid (by decide) s3
  have diff : [p,q,r,s].Nodup := by
    simp only [List.nodup_cons,List.mem_cons,List.not_mem_nil,List.nodup_nil]
    grind
  intro x hx
  have used := allUsed hp hq hr hs diff x hx
  simp only [List.mem_cons,List.not_mem_nil,or_false] at used
  rcases used with rfl | rfl | rfl | rfl <;> assumption

def Mask (a b c d : Raw) := bit a ||| bit b ||| bit c ||| bit d = 15

theorem mask {e : Env} {m a b c d : Raw} (ha : Good e m a) (hb : Good e m b)
    (hc : Good e m c) (hd : Good e m d) :
    Mask a b c d ↔ ∀ i, i < 4 → ∃ x ∈ [a,b,c,d], Activation.counter e m x (UInt8.ofNat i) := by
  have bits (x : Raw) : bit x = 1 <<< UInt64.ofNat (byte x 10).toNat := by
    have eq : (byte x 10).toUInt64 = UInt64.ofNat (byte x 10).toNat := by
      rw [← UInt64.toNat_inj,UInt8.toNat_toUInt64,UInt64.toNat_ofNat',
        Nat.mod_eq_of_lt (by have := (byte x 10).toNat_lt;omega)]
    rw [bit,eq]
  have h := ActivateProof.coverage ⟨_,ha.1⟩ ⟨_,hb.1⟩ ⟨_,hc.1⟩ ⟨_,hd.1⟩
  rw [Mask,bits,bits,bits,bits,h]
  constructor
  · intro cover i hi
    have witness {x : Raw} (g : Good e m x) (same : (⟨i,hi⟩ : Fin 4) = ⟨_,g.1⟩) :
        Activation.counter e m x (UInt8.ofNat i) := by
      have eq : i = (byte x 10).toNat := congrArg Fin.val same
      rw [eq,UInt8.ofNat_toNat];exact g.2
    rcases cover ⟨i,hi⟩ with one | two | three | four
    · exact ⟨a,by simp,witness ha one⟩
    · exact ⟨b,by simp,witness hb two⟩
    · exact ⟨c,by simp,witness hc three⟩
    · exact ⟨d,by simp,witness hd four⟩
  · intro cover i
    obtain ⟨x,hx,ok⟩ := cover i.val i.isLt
    have eq := (valid i.isLt ok).2.symm
    simp only [List.mem_cons,List.not_mem_nil,or_false] at hx
    simp only [Fin.ext_iff]
    rcases hx with rfl | rfl | rfl | rfl <;> simp [eq]

def Set (e : Env) (m a b c d : Raw) :=
  Good e m a ∧ Good e m b ∧ Good e m c ∧ Good e m d ∧ Mask a b c d

theorem set (e : Env) (m a b c d : Raw)
    (distinct : [a.account.key,b.account.key,c.account.key,d.account.key].Nodup) :
    Activation.counters e m [a,b,c,d] = true ↔ Set e m a b c d := by
  constructor
  · intro h
    have all := allGood h
    have ha := all a (by simp)
    have hb := all b (by simp)
    have hc := all c (by simp)
    have hd := all d (by simp)
    exact ⟨ha,hb,hc,hd,(mask ha hb hc hd).mpr (((Activation.counterSet ..).mp h).2.2)⟩
  · rintro ⟨ha,hb,hc,hd,cover⟩
    exact (Activation.counterSet ..).mpr ⟨distinct,rfl,(mask ha hb hc hd).mp cover⟩

end Program.ActivateShards
