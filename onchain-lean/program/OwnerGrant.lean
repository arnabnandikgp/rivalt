import OwnerClock
import OwnerRetire

/-! Verify the delegate record against the signed request bytes, using
the actual modeled clock response when a grant needs an expiry check. -/
namespace Program.OwnerGrant
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts
open OwnerPair OwnerBytes OwnerEntry OwnerClock OwnerEvents OwnerImage

def granted (m : Raw) (seq : UInt64) (xs : Bytes) : Raw :=
  {m with data := put (write64 m.data 101 seq) 109 (xs.drop 8)}

theorem layout (m ix : Ptr) (endM : m.toNat+1698 ≤ ix.toNat)
    (endIx : ix.toNat+49 ≤ 2^64) : DelegateLayout m ix := by
  have next : (m+101).toNat = m.toNat+101 :=
    u64_add_ofNat_toNat_noWrap (k := 101) (by omega)
  have dst : (m+109).toNat = m.toNat+109 :=
    u64_add_ofNat_toNat_noWrap (k := 109) (by omega)
  have src : (ix+8).toNat = ix.toNat+8 :=
    u64_add_ofNat_toNat_noWrap (k := 8) (by omega)
  refine ⟨⟨?_,?_,?_⟩,by omega,by omega⟩ <;>
    rw [show (41:UInt64).toNat = 41 by rfl] <;> omega

theorem quietCopy (s : SvmState) (d p n : Ptr) : traceOf (afterCopy s d p n) = traceOf s := rfl

theorem written {t : SvmState} {p ix : Ptr} {m : Raw} {data : Bytes}
    (ma : BytesAt t p m.data) (req : BytesAt t ix data)
    (size : m.data.length = 1698) (len : data.length = 49)
    (h : DelegateLayout p ix) (seq : UInt64) :
    let post := afterCopy (t.writeU64 (p+101) seq) (p+109) (ix+8) 41
    StoreImage.Updated t post p (granted m seq data).data ∧
      (granted m seq data).data.length = 1698 := by
  have rev := StoreImage.word ma 101 seq (by omega)
  rw [show UInt64.ofNat 101 = 101 by rfl] at rev
  have long : (write64 m.data 101 seq).length = 1698 :=
    (length64 _ _ _ (by omega)).trans size
  have short : (data.drop 8).length = 41 := by rw [List.length_drop,len]
  have same := (overwrite (write64 m.data 101 seq) (data.drop 8) 109 (by omega)).1
  let u := t.writeU64 (p+101) seq
  have copied : StoreImage.Updated u (afterCopy u (p+109) (ix+8) 41) p (granted m seq data).data := by
    apply StoreImage.put rev.data 109 (data.drop 8) (by omega) (by omega)
    · intro i hi
      have small : i < 41 := by omega
      have source := h.source
      have endIx := h.span.fromFit
      have fits := ma.fits
      have head : (p+101).toNat = p.toNat+101 :=
        u64_add_ofNat_toNat_noWrap (k := 101) (by omega)
      change (ix+8).toNat + 41 ≤ 2^64 at endIx
      have ptr : (ix+8+UInt64.ofNat i).toNat = (ix+8).toNat+i :=
        u64_add_ofNat_toNat_noWrap (by omega)
      rw [show UInt64.ofNat 109 = 109 by rfl,inside u (p+109) (ix+8) 41 i small]
      unfold u
      rw [MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega),
        List.getElem_drop,← req.data _ (by omega),UInt64.ofNat_add,← UInt64.add_assoc]
      rfl
    · intro x no
      rw [short] at no
      exact outside _ _ _ _ h.span _ no
    · exact quietCopy u _ _ _
  exact ⟨StoreImage.compose rev copied same.symm,same.trans long⟩

theorem fromPrefix {s t : SvmState} {p : Ptr} {xs : List SerializedAccSpec}
    {m : Raw} {data : Bytes} {now : RiskWire.Clock}
    (len : data.length = 49) (ms : m.data.length = 1698)
    (aboveM : s.stackSp.toNat ≤ (parent p xs).toNat)
    (aboveIx : s.stackSp.toNat ≤ (message p xs).toNat) (ready : Ready s t p xs m data)
    (aligned : Aligned s) (clock : s.unixTimestamp.toBitVec.toInt = now.time) :
    ∃ c, BytesAt c (parent p xs) m.data ∧ BytesAt c (message p xs) data ∧
      (∀ x : Ptr, s.stackSp.toNat ≤ x.toNat → c.mem x = s.mem x) ∧
      traceOf c = traceOf s ∧
      Owner.delegate (parent p xs) (message p xs) t =
        OwnerDelegate.authorize (parent p xs) (message p xs)
          (OwnerDelegate.approved m data now.time) c := by
  have image := OwnerRead.delegate ready.ix len
  by_cases flag : t.readU8 (message p xs+48) = 0
  · exact ⟨t,ready.margin,ready.ix,ready.above.keep,ready.trace,
      OwnerDelegate.revoke image flag _ _ _⟩
  obtain ⟨call,frame,same,read⟩ := timestamp aligned ready.level
  have le : t.stackSp.toNat ≤ s.stackSp.toNat := by have := ready.level; omega
  have ma := OwnerScratch.keepInput ready.margin (Nat.le_trans le aboveM) frame
  have ins := OwnerScratch.keepInput ready.ix (Nat.le_trans le aboveIx) frame
  refine ⟨stamp t,ma,ins,fun x hi => (frame.keep _ (Nat.le_trans le hi)).trans
    (ready.above.keep x hi),same.trans ready.trace,?_⟩
  have alloc : stackAlloc 40 t = .ok (buffer t) {t with stackSp := buffer t} := rfl
  have kind : (stamp t).readU8 (parent p xs+79) = byte m 79 :=
    AccountImage.asByte ma 79 (by rw [ms]; decide)
  have time : t.unixTimestamp = s.unixTimestamp := congrArg Prod.fst ready.trace
  rw [OwnerDelegate.issue image flag m alloc call kind,read,time,clock]

theorem authorized {s t : SvmState} {p : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {o m : Raw} {data : Bytes} {now : RiskWire.Clock}
    (link : Linked s p xs r o m 49 data) (ready : Ready s t p xs m data)
    (aligned : Aligned s) (clock : s.unixTimestamp.toBitVec.toInt = now.time) :
    ∃ c, BytesAt c (parent p xs) m.data ∧ BytesAt c (message p xs) data ∧
      (∀ x : Ptr, s.stackSp.toNat ≤ x.toNat → c.mem x = s.mem x) ∧
      traceOf c = traceOf s ∧
      Owner.delegate (parent p xs) (message p xs) t =
        OwnerDelegate.authorize (parent p xs) (message p xs)
          (OwnerDelegate.approved m data now.time) c := by
  exact fromPrefix link.length link.size link.aboveM link.aboveIx ready aligned clock

abbrev tag : Bytes := [242,30,46,76,108,235,128,181]

theorem trace (r : Runtime) (now : RiskWire.Clock) (o m : Raw) (data : Bytes)
    (request : data.take 8 = tag) (len : data.length = 49) :
    OwnerFault.first (OwnerFault.checks r now data [o,m]) =
      if Venue.Owner.margin r o m then
        if OwnerDelegate.approved m data now.time then
          if (Transfer.next (word m 101)).isSome then none else some (.custom 6010)
        else some (.custom 6001)
      else some (.custom 6005) := by
  simp [OwnerFault.checks,request,len,tag,OwnerFault.grant,OwnerFault.first,OwnerFault.revision,
    OwnerDelegate.approved,OwnerDelegate.address]
  rfl

theorem preparedResult {s t : SvmState} {p : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {o m : Raw} {data : Bytes} {now : RiskWire.Clock}
    (ready : Ready s t p xs m data) (len : data.length = 49) (ms : m.data.length = 1698)
    (aboveM : s.stackSp.toNat ≤ (parent p xs).toNat)
    (aboveIx : s.stackSp.toNat ≤ (message p xs).toNat)
    (request : data.take 8 = tag)
    (apart : (parent p xs).toNat+1698 ≤ (message p xs).toNat)
    (aligned : Aligned s) (clock : s.unixTimestamp.toBitVec.toInt = now.time) :
    OwnerRetire.Matches s p xs r now o m data
      (if Venue.Owner.margin r o m then select (parent p xs) (message p xs) 49 t
       else .err 6005 t) := by
  have discriminator : t.readU64 (message p xs) = 0xb580eb6c4c2e1ef2 :=
    (AccountImage.tagEq ready.ix (by omega) _).mpr request
  rw [OwnerPair.delegateStep _ _ _ discriminator]
  have first := trace r now o m data request len
  cases active : Venue.Owner.margin r o m
  · apply OwnerRetire.failure ready.trace
    rw [first,active]; rfl
  obtain ⟨c,ma,ins,keep,silent,auth⟩ := fromPrefix len ms aboveM aboveIx ready aligned clock
  have valid := layout (parent p xs) (message p xs) apart (by rw [← len]; exact ins.fits)
  have rev : c.readU64 (parent p xs+101) = word m 101 :=
    OwnerRead.wordAt ma 101 (by rw [ms]; decide)
  rw [ite_eq_left rfl,auth,OwnerBytes.delegateStep _ _ _ _ valid,rev]
  cases ok : OwnerDelegate.approved m data now.time
  · apply OwnerRetire.failure silent
    rw [first,active,ok]; rfl
  rw [ite_eq_left rfl]
  cases seq : Transfer.next (word m 101) with
  | none =>
    apply OwnerRetire.failure silent
    rw [first,active,ok,seq]; rfl
  | some next =>
    have permitted : Venue.Owner.delegate m data now.time = some (granted m next data) := by
      unfold OwnerDelegate.approved OwnerDelegate.address at ok
      simp [Venue.Owner.delegate,ok,seq,granted,guard]
    obtain ⟨writes,size⟩ := written ma ins ms len valid next
    apply OwnerRetire.success (out := granted m next data) keep silent writes size
    have other : data ≠ [116,223,191,72,63,82,23,90] := by intro h; simp [h] at len
    simp [Membership.dispatch,other,Venue.Owner.dispatch,active,permitted,request,tag,len,guard]

theorem agrees {s : SvmState} {p : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {o m : Raw} {data : Bytes} {now : RiskWire.Clock}
    (link : Linked s p xs r o m 49 data) (init : Initialized r o m)
    (request : data.take 8 = tag)
    (apart : (parent p xs).toNat+1698 ≤ (message p xs).toNat)
    (aligned : Aligned s) (clock : s.unixTimestamp.toBitVec.toInt = now.time) :
    OwnerRetire.Matches s p xs r now o m data (Owner.entry p s) := by
  obtain ⟨t,ready,step⟩ := prepared link init
  rw [step]
  exact preparedResult ready link.length link.size link.aboveM link.aboveIx request apart aligned clock

end Program.OwnerGrant
