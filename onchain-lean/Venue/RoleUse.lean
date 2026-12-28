import Venue.GovernContract

/-! Reporter authority is evaluated at use. A successful role change
replaces the expiry and enabled bit and leaves the identity intact. -/
namespace Venue.RoleUse
open Wire CashWire CashAccounts Governance

theorem decodeBound (bs : Bytes) : decode bs < 256^bs.length := by
  induction bs with
  | nil => decide
  | cons x xs ih =>
    rw [List.length_cons,Nat.pow_succ,decode]
    have := x.toNat_lt
    omega

theorem signedRange (ix : Bytes) (len : ix.length = 16) :
    -(2^63) ≤ RiskWire.signed ix 8 8 ∧ RiskWire.signed ix 8 8 < 2^63 := by
  have h := decodeBound ((ix.drop 8).take 8)
  rw [show ((ix.drop 8).take 8).length = 8 by simp [len]] at h
  unfold RiskWire.signed Wire.read
  dsimp only
  split <;> omega

theorem written {r post : Raw} {expiry now : Int}
    (size : r.data.length = 88) (range : -(2^63) ≤ expiry ∧ expiry < 2^63)
    (h : renew r expiry now = some post) :
    post.account = r.account ∧ post.data.length = 88 ∧ post.data.take 79 = r.data.take 79 ∧
    FundingWire.int post 79 8 = expiry ∧ byte post 87 = (if expiry = 0 then 0 else 1) ∧
    renew post expiry now = some post := by
  obtain ⟨ok,rfl⟩ := renewal.mp h
  let n := (expiry % 2^64).toNat
  let flag : UInt8 := if expiry == 0 then 0 else 1
  let bytes := encode 8 n ++ [flag]
  have width9 : bytes.length = 9 := by simp [bytes,width]
  have putAt := overwrite r.data bytes 79 (by omega)
  let after := put r.data 79 bytes
  have contents : after.drop 79 = bytes := by
    have h := putAt.2.2.1
    rw [List.take_of_length_le (by simp only [List.length_drop,putAt.1];omega)] at h
    exact h
  have epoch : read after 79 8 = n := by
    rw [Wire.read,contents,show bytes.take 8 = encode 8 n by
      simpa only [width] using (List.take_left (l₁ := encode 8 n) (l₂ := [flag]))]
    apply roundTrip
    unfold n
    omega
  have enabled : read after 87 1 = flag.toNat := by
    have tail : after.drop 87 = [flag] := by
      rw [show 87 = 79+8 from rfl,← List.drop_drop,contents]
      simpa only [width] using (List.drop_left (l₁ := encode 8 n) (l₂ := [flag]))
    simp [Wire.read,tail,decode]
  refine ⟨rfl,putAt.1.trans size,putAt.2.1,?_,?_,renewal.mpr ⟨ok,?_⟩⟩
  · change RiskWire.signed after 79 8 = expiry
    simp only [RiskWire.signed,epoch,n]
    split <;> omega
  · change UInt8.ofNat (read after 87 1) = _
    rw [enabled,UInt8.ofNat_toNat]
    simp [flag]
  · have fixed : put after 79 bytes = after := by
      have head : after.take 79 = r.data.take 79 := putAt.2.1
      have tail : after.drop (79+bytes.length) = r.data.drop (79+bytes.length) := putAt.2.2.2
      change after.take 79 ++ bytes ++ after.drop (79+bytes.length) = _
      rw [head,tail]
      rfl
    exact congrArg (fun data => {r with data}) fixed.symm

theorem sampleRequires {e : Env} {r m st b a f x : Raw} {ix : Bytes} {out : Raw × Bytes}
    (ok : FundingWire.sample e r m st b a f x ix = some out) :
    r.signer ∧ key b 42 = r.account.key ∧ field b 74 4 = field m 42 4 ∧ byte b 78 = 1 ∧
    byte b 87 = 1 ∧ e.clock.time < FundingWire.int b 79 8 ∧ word a 169 = word st 42 := by
  simp [FundingWire.sample,guard,Option.bind_eq_some_iff] at ok
  obtain ⟨signer,k,mid,tag,on,live,rev,_⟩ := ok.1
  exact ⟨signer,k,mid,tag,on,live,rev⟩

theorem atUse {e current : Env} {g p d b post r m st a f x : Raw}
    {change report : Bytes} {out : Raw × Bytes}
    (update : GovernContract.Contract e change [g,p,d,b] ([g,p,d,post],[]))
    (ok : FundingWire.sample current r m st post a f x report = some out) :
    let expiry := RiskWire.signed change 8 8
    r.signer ∧ key post 42 = r.account.key ∧ field post 74 4 = field m 42 4 ∧
    byte post 78 = 1 ∧ expiry ≠ 0 ∧ current.clock.time < expiry ∧ word a 169 = word st 42 := by
  have changeRole : GovernContract.RoleChange e change g p d b ([g,p,d,post],[]) := update.2
  obtain ⟨_,len,record,_,_,valid,eq⟩ := changeRole
  simp only [Prod.mk.injEq,List.cons.injEq,and_true,true_and] at eq
  have stored := written record.2.2.1 (signedRange change len) (renewal.mpr ⟨valid,eq⟩)
  obtain ⟨_,_,_,time,flag,_⟩ := stored
  obtain ⟨signer,k,mid,tag,on,live,rev⟩ := sampleRequires ok
  rw [time] at live
  rw [flag] at on
  refine ⟨signer,k,mid,tag,?_,live,rev⟩
  intro zero
  rw [ite_eq_left zero] at on
  contradiction

theorem disabled {e current : Env} {g p d b post : Raw} {change : Bytes}
    (update : GovernContract.Contract e change [g,p,d,b] ([g,p,d,post],[]))
    (expired : RiskWire.signed change 8 8 = 0 ∨ RiskWire.signed change 8 8 ≤ current.clock.time)
    (r m st a f x : Raw) (report : Bytes) :
    FundingWire.sample current r m st post a f x report = none := by
  cases ok : FundingWire.sample current r m st post a f x report with
  | none => rfl
  | some out =>
    obtain ⟨_,_,_,_,active,future,_⟩ := atUse update ok
    exact (expired.elim active (fun h => by omega)).elim

theorem refused {e current : Env} {g p d b post : Raw} {change : Bytes}
    (update : GovernContract.Contract e change [g,p,d,b] ([g,p,d,post],[]))
    (expired : RiskWire.signed change 8 8 = 0 ∨ RiskWire.signed change 8 8 ≤ current.clock.time)
    (r m st a f x : Raw) (report : Bytes) :
    FundingWire.dispatch current report [r,d,m,st,post,a,f,x] = none := by
  simp [FundingWire.dispatch,disabled update expired,guard]

theorem stale {e : Env} {st a : Raw} (old : word a 169 ≠ word st 42)
    (r d m b f x : Raw) (report : Bytes) :
    FundingWire.dispatch e report [r,d,m,st,b,a,f,x] = none := by
  have fail : FundingWire.sample e r m st b a f x report = none := by
    cases ok : FundingWire.sample e r m st b a f x report with
    | none => rfl
    | some out =>
      obtain ⟨_,_,_,_,_,_,rev⟩ := sampleRequires ok
      exact (old rev).elim
  simp [FundingWire.dispatch,fail,guard]

end Venue.RoleUse
