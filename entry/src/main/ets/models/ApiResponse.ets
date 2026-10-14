/**
 * 通用 API 响应包装（api.jandan.net v1）
 */
export interface ApiResponse<T> {
  code: number;
  msg: string;
  data: T;
}
