import Venue.OwnerFrame

/-! Economic projection of the two mutable account types. Include all
nonempty slot bytes so any subsequent per-market valuation sees the same
lot, claims, reservations, generation and account attribution. -/
namespace Venue.OwnerBook
open CashWire Wire Venue.Membership CashAccounts

def material (s : Slot) : Bool :=
  read s.2 4 72 != 0 || read s.2 84 12 != 0

def live (m : Raw) := (slots m).filter material

theorem zeros (n : Nat) : decode (List.replicate n 0) = 0 := by
  induction n with
  | zero => rfl
  | succ n ih => simp [List.replicate_succ,decode,ih]

theorem empty (id : UInt32) : material (fresh id) = false := by
  have head : ((fresh id).2.drop 4).take 72 = List.replicate 72 0 := by
    have h : (encode 4 id.toNat).length = 4 := width _ _
    simp [fresh,List.append_assoc,h]
  have tail : ((fresh id).2.drop 84).take 12 = List.replicate 12 0 := by
    have h : (encode 4 id.toNat).drop 84 = [] := List.drop_eq_nil_of_le (by rw [width]; decide)
    simp [fresh,List.append_assoc,List.drop_append,width,h]
  rw [material,Wire.read,Wire.read,head,tail,zeros,zeros]
  rfl

theorem noNewObligation (id : UInt32) (xs : List Slot) :
    (Membership.insert (fresh id) xs).filter material = xs.filter material := by
  induction xs with
  | nil => simp [Membership.insert,empty]
  | cons a as ih =>
    rw [Membership.insert]
    split <;> simp [List.filter_cons,empty,ih]

theorem sameSlots (x y : Raw) (h : x.data.drop 150 = y.data.drop 150) : slots x = slots y := by
  have shift (i : Nat) : x.data.drop (154 + 96*i) = y.data.drop (154 + 96*i) := by
    rw [show 154 + 96*i = 150 + (4 + 96*i) by omega,← List.drop_drop,h,List.drop_drop]
  simp only [slots,RiskWire.marketAt,Wire.read,h,shift]

def exposure (m : Raw) :=
  (m.account.key,key m 10,key m 42,word m 91,word m (154 + 96*read m.data 150 4),live m)

theorem untouchedSuffix (data v : Bytes) (i j : Nat) (h : i + v.length ≤ j) (fits : j ≤ data.length) :
    (put data i v).drop j = data.drop j := by
  have ht := (overwrite data v i (by omega)).2.2.2
  have hq := congrArg (List.drop (j - (i + v.length))) ht
  simpa only [List.drop_drop,Nat.add_sub_of_le h] using hq

theorem sameExposure (m post : Raw) (id : post.account = m.account)
    (hdr : post.data.take 74 = m.data.take 74) (held : word post 91 = word m 91)
    (tail : post.data.drop 150 = m.data.drop 150) : exposure post = exposure m := by
  have keys (i : Nat) (h : i+32 ≤ 74) : key post i = key m i := by
    have part (xs : Bytes) : Wire.read xs i 32 = Wire.read (xs.take 74) i 32 := by
      simp only [Wire.read,List.drop_take,List.take_take,Nat.min_eq_left (show 32 ≤ 74-i by omega)]
    rw [key,key,part,hdr,←part]
  have count : Wire.read post.data 150 4 = Wire.read m.data 150 4 := by rw [Wire.read,Wire.read,tail]
  have atEnd (i : Nat) : word post (154 + 96*i) = word m (154 + 96*i) := by
    rw [word,word,Wire.read,Wire.read,show 154 + 96*i = 150 + (4 + 96*i) by omega,
      ← List.drop_drop,tail,List.drop_drop]
  simp only [exposure,live,id,keys 10 (by decide),keys 42 (by decide),held,count,
    atEnd,sameSlots post m tail]

theorem unchangedHead (data v : Bytes) (i j : Nat) (h : j ≤ i) (fits : i + v.length ≤ data.length) :
    (put data i v).take j = data.take j := by
  have step := congrArg (List.take j) (overwrite data v i fits).2.1
  simpa only [List.take_take,Nat.min_eq_left h] using step

theorem attachPreserved {m post : Raw} {id : UInt32} (size : m.data.length = 1698)
    (sorted : (slots m).Pairwise before) (h : update m id = some post) :
    exposure post = exposure m ∧ word post 83 = word m 83 := by
  obtain ⟨hp,hs,_,_,session⟩ := SlotWire.readback size sorted h
  obtain ⟨ha,_,head,_,_⟩ := updateFrame size sorted h
  have valid := h
  simp [update,Option.bind_eq_some_iff,Prod.exists] at valid
  obtain ⟨ys,s,ad,_⟩ := valid
  obtain ⟨old,_,unique,_,_⟩ := add_iff.mp ad
  have eq := List.Perm.eq_of_pairwise (fun a b _ _ ab ba => by unfold before at *; omega)
    hs (ordered (x := fresh id) sorted unique) (hp.trans (retained _ _).symm)
  have below (i n : Nat) (h : i+n ≤ 101) : Wire.read post.data i n = Wire.read m.data i n := by
    have part (xs : Bytes) : Wire.read xs i n = Wire.read (xs.take 101) i n := by
      simp only [Wire.read,List.drop_take,List.take_take,Nat.min_eq_left (show n ≤ 101-i by omega)]
    rw [part,head,←part]
  simp only [exposure,live,eq,noNewObligation,session,old,ha]
  simp only [key,word,below 83 8 (by decide),
    below 91 8 (by decide),below 10 32 (by decide),below 42 32 (by decide),and_self]

theorem movedMargin (m : Raw) (n s : UInt64) (size : m.data.length = 1698) :
    let post := Owner.withWord (Owner.withWord m 83 n) 101 s
    exposure post = exposure m ∧ word post 83 = n := by
  have hf := Owner.cashReadback m n s size
  refine ⟨sameExposure m _ rfl ?_ hf.2.2.1 ?_,hf.1⟩
  · have len := length64 m.data 83 n (by omega)
    simp only [Owner.withWord]
    rw [write64,unchangedHead _ _ _ _ (by decide) (by rw [width];omega),
      write64,unchangedHead _ _ _ _ (by decide) (by rw [width];omega)]
  · simpa only [List.drop_drop] using congrArg (List.drop 41) hf.2.2.2.2

theorem headerOnly {m post : Raw} (account : post.account = m.account)
    (head : post.data.take 99 = m.data.take 99)
    (tail : post.data.drop 150 = m.data.drop 150) :
    exposure post = exposure m ∧ word post 83 = word m 83 := by
  have pre := congrArg (List.take 74) head
  simp only [List.take_take,Nat.min_eq_left (by decide : 74 ≤ 99)] at pre
  have below (i : Nat) (h : i+8 ≤ 99) : word post i = word m i := by
    have part (xs : Bytes) : Wire.read xs i 8 = Wire.read (xs.take 99) i 8 := by
      simp only [Wire.read,List.drop_take,List.take_take,Nat.min_eq_left (show 8 ≤ 99-i by omega)]
    rw [word,word,part,head,←part]
  exact ⟨sameExposure m post account pre (below 91 (by decide)) tail, below 83 (by decide)⟩

theorem delegatePreserved {m post : Raw} {ix : Bytes} {now : Int}
    (size : m.data.length = 1698) (len : ix.length = 49) (h : Owner.delegate m ix now = some post) :
    exposure post = exposure m ∧ word post 83 = word m 83 := by
  obtain ⟨_,head,_,tail,_⟩ := Owner.delegateReadback h size len
  apply headerOnly _ _ tail
  · obtain ⟨_,_,_,rfl⟩ := Owner.delegate_iff.mp h
    rfl
  · simpa only [List.take_take,Nat.min_eq_left (by decide : 99 ≤ 101)] using congrArg (List.take 99) head

theorem retirePreserved {m post : Raw} (size : m.data.length = 1698)
    (h : Owner.closeMargin m = some post) :
    exposure post = exposure m ∧ word post 83 = word m 83 := by
  obtain ⟨_,ha,_,_,hc,_,frame⟩ := OwnerFrame.closedMargin size h
  obtain ⟨_,_,cash,_,s,_,rfl⟩ := Owner.retireMargin.mp h
  have len := length64 m.data 101 s (by omega)
  refine ⟨sameExposure m _ ha ?_ (congrArg UInt64.ofNat (frame 91 8 (by decide) (by decide))) ?_,
    hc.trans cash.symm⟩
  · simp only
    rw [unchangedHead _ _ _ _ (by decide) (by simp;omega),write64,
      unchangedHead _ _ _ _ (by decide) (by rw [width];omega)]
  · simp only
    rw [untouchedSuffix _ _ _ _ (by decide) (by omega), write64,
      untouchedSuffix _ _ _ _ (by rw [width];decide) (by omega)]

def child (p : Raw) :=
  (p.account.key,key p 10,read p.data 42 2,read p.data 53 76,read p.data 137 20)

theorem childPreserved {m p a b : Raw} (ms : m.data.length = 1698) (ps : p.data.length = 157)
    (h : Owner.closeIsolated m p = some (a,b)) :
    exposure a = exposure m ∧ word a 83 = word m 83 ∧ child b = child p ∧ word b 45 = word p 45 := by
  obtain ⟨_,ha,_,_,hc,_,_,_,_,_,frame,_⟩ := OwnerFrame.closedChild ms ps h
  have cp : child b = child p := by
    simp only [child,ha,key,frame 10 32 (by decide) (by decide),frame 42 2 (by decide) (by decide),
      frame 53 76 (by decide) (by decide),frame 137 20 (by decide) (by decide)]
  obtain ⟨cash,_,_,g,s,_,_,rfl,rfl⟩ := Owner.retirePosition.mp h
  have len := length64 m.data 101 s (by omega)
  refine and_assoc.mp ⟨headerOnly rfl ?_ ?_,cp,hc.trans cash.symm⟩
  · simp only
    rw [unchangedHead _ _ _ _ (by decide) (by rw [width];omega),write64,
      unchangedHead _ _ _ _ (by decide) (by rw [width];omega)]
  · simp only
    rw [untouchedSuffix _ _ _ _ (by rw [width];decide) (by omega),write64,
      untouchedSuffix _ _ _ _ (by rw [width];decide) (by omega)]

def balance (a : Raw) (off : Nat) := (word a off).toNat

theorem transferred {o m d : Raw} {s n : UInt64} {out : Owner.Change}
    (ms : m.data.length = 1698) (ds : d.data.length = 1698) (h : Owner.internal o m d s n = some out) :
    exposure out.first = exposure m ∧ exposure out.second = exposure d ∧
    balance out.first 83 + balance out.second 83 = balance m 83 + balance d 83 := by
  obtain ⟨l,t,a,b,pay,_,_,rfl⟩ := Owner.internal_iff.mp h
  obtain ⟨hf,lc⟩ := movedMargin m l a ms
  obtain ⟨hs,tc⟩ := movedMargin d t b ds
  refine ⟨hf,hs,?_⟩
  simp only [balance,lc,tc]
  omega

theorem moved {o m p : Raw} {s n : UInt64} {into : Bool} {out : Owner.Change}
    (ms : m.data.length = 1698) (ps : p.data.length = 157)
    (h : Owner.movePosition o m p s n into = some out) :
    exposure out.first = exposure m ∧ child out.second = child p ∧
    balance out.first 83 + balance out.second 45 = balance m 83 + balance p 45 := by
  have amount := (Owner.isolatedExact h ms ps).1
  obtain ⟨_,_,l,t,a,_,_,rfl⟩ := Owner.isolated_iff.mp h
  refine ⟨(movedMargin m _ a ms).1,?_,amount⟩
  simp only [child,key,Owner.withWord]
  repeat rw [disjoint64 _ _ _ (by omega) _ _ (by decide)]

def Preserved (xs ys : List Raw) : Prop :=
  match xs,ys with
  | [o,m],[owner,a] => owner = o ∧ exposure a = exposure m ∧ word a 83 = word m 83
  | [o,m,d],[owner,a,b] =>
    owner = o ∧ exposure a = exposure m ∧
    if d.data.length = 1698 then
      exposure b = exposure d ∧ balance a 83 + balance b 83 = balance m 83 + balance d 83
    else if d.data.length = 157 then
      child b = child d ∧ balance a 83 + balance b 45 = balance m 83 + balance d 45
    else b = d ∧ word a 83 = word m 83
  | _,_ => False

theorem marginSize {r : Runtime} {o m : Raw} (hm : Owner.margin r o m = true) :
    m.data.length = 1698 := (OwnerContract.active_iff r o m).mp hm |>.2.2.2.1

theorem pair {r : Runtime} {now : RiskWire.Clock} {ix : Bytes} {o m : Raw} {ys : List Raw}
    {es : List Bytes} (h : Owner.dispatch r now ix [o,m] = some (ys,es)) :
    Preserved [o,m] ys := by
  simp [Owner.dispatch,Option.bind_eq_some_iff,OwnerContract.guarded] at h
  obtain ⟨hm,h⟩ := h
  split at h
  · simp [Option.bind_eq_some_iff] at h
    obtain ⟨a,ok,rfl,_⟩ := h
    exact ⟨rfl,retirePreserved (marginSize hm) ok⟩
  · simp [Option.bind_eq_some_iff,OwnerContract.guarded] at h
    obtain ⟨⟨_,len⟩,a,ok,rfl,_⟩ := h
    exact ⟨rfl,delegatePreserved (marginSize hm) len ok⟩

theorem three {r : Runtime} {now : RiskWire.Clock} {ix : Bytes} {o m p : Raw} {ys : List Raw}
    {es : List Bytes} (h : Owner.dispatch r now ix [o,m,p] = some (ys,es)) :
    Preserved [o,m,p] ys := by
  simp [Owner.dispatch] at h
  split at h
  · simp [Option.bind_eq_some_iff,OwnerContract.guarded] at h
    obtain ⟨shared,a,ok,rfl,_⟩ := h
    simp [Owner.shares] at shared
    have ds := marginSize shared.1.1.1.2
    have ms := marginSize shared.1.1.1.1
    simpa only [Preserved,ds,↓reduceIte, true_and] using transferred ms ds ok
  · simp [Option.bind_eq_some_iff,OwnerContract.guarded] at h
    obtain ⟨iso,h⟩ := h
    have info := (OwnerContract.child_iff r o m p).mp iso
    have ms := info.1.2.2.2.1
    have ps := info.2.2.2.2.2.1
    split at h
    · simp [Option.bind_eq_some_iff] at h
      obtain ⟨a,b,ok,rfl,_⟩ := h
      obtain ⟨hf,hcash,hchild,hp⟩ := childPreserved ms ps ok
      simp [Preserved,ps,hf,hchild,balance,hcash,hp]
    · simp [Option.bind_eq_some_iff,OwnerContract.guarded] at h
      obtain ⟨_,a,ok,rfl,_⟩ := h
      simpa [Preserved,ps] using moved ms ps ok

theorem conserved {r : Runtime} {now : RiskWire.Clock} {ix : Bytes} {xs ys : List Raw}
    {es : List Bytes}
    (orderedInput : ∀ o m a, xs = [o,m,a] → (slots m).Pairwise before)
    (h : Membership.dispatch r now ix xs = some (ys,es)) : Preserved xs ys := by
  unfold Membership.dispatch at h
  split at h
  · rcases xs with _|⟨o,_|⟨m,_|⟨a,_|⟨d,rest⟩⟩⟩⟩ <;> try contradiction
    simp [Option.bind_eq_some_iff,Membership.run,OwnerContract.guarded] at h
    obtain ⟨p,⟨h1,upd⟩,rfl,_⟩ := h
    obtain ⟨h2,_⟩ := h1
    obtain ⟨⟨⟨⟨hm,_⟩,schema⟩,_⟩,_⟩ := h2
    have size : a.data.length = 83 := by simp [RiskWire.schema] at schema; grind
    obtain ⟨hp,hc⟩ := attachPreserved (marginSize hm) (orderedInput o m a rfl) upd
    simp [Preserved,size,hp,hc]
  · rcases xs with _|⟨o,_|⟨m,_|⟨d,_|⟨a,rest⟩⟩⟩⟩ <;> try contradiction
    · exact pair h
    · exact three h

end Venue.OwnerBook
