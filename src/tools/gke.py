
from __future__ import annotations

import json
import base64
from mcp.server.fastmcp import FastMCP
from kubernetes import client, config
from kubernetes.client.rest import ApiException
from src.gcp_client import gcp_get, gcp_list_all, get_project_id, CONTAINER_BASE

def register(mcp: FastMCP):
    
    @mcp.tool()
    async def list_gke_clusters(location: str = "-") -> list[dict]:
        """
        List GKE clusters.

        Args:
            location (str): Region or zone (e.g 'us-central1'). Use "-" for all locations.
        """
        project = get_project_id()
        url  = f"{CONTAINER_BASE}/{project}/locations/{location}/clusters"
        data = await gcp_get(url)
        return data.get("clusters", [])
    
    @mcp.tool()
    async def get_gke_cluster(location: str, cluster_name: str) -> dict:
        """
        Get details of a specific GKE cluster.

        Args:
            location (str): Region or zone where the cluster is located.
            cluster_id (str): Name of the GKE cluster.
        """
        project = get_project_id()
        url  = f"{CONTAINER_BASE}/{project}/locations/{location}/clusters/{cluster_name}"
        return await gcp_get(url)
    
    @mcp.tool()
    async def list_gke_node_pools(location: str, cluster_name: str) -> list[dict]:
        """
        List node pools in a GKE cluster.

        Args:
            location (str): Region or zone where the cluster is located.
            cluster_id (str): Name of the GKE cluster.
        """
        project = get_project_id()
        url  = f"{CONTAINER_BASE}/{project}/locations/{location}/clusters/{cluster_name}/nodePools"
        data = await gcp_get(url)
        return data.get("nodePools", [])
    
    @mcp.tool()
    async def get_gke_node_pool(location: str, cluster_name: str, node_pool_name: str) -> dict:
        """
        Get details of a specific node pool in a GKE cluster.

        Args:
            location (str): Region or zone where the cluster is located.
            cluster_id (str): Name of the GKE cluster.
            node_pool_id (str): Name of the node pool.
        """
        project = get_project_id()
        url  = (f"{CONTAINER_BASE}/{project}/locations/{location}"    
             f"/clusters/{cluster_name}/nodePools/{node_pool_name}"
        )
        return await gcp_get(url)
    
    @mcp.tool()
    async def get_gke_server_config(location: str) -> dict:
        """
        Get GKE server configuration for a specific location.

        Args:
            location (str): Region or zone (e.g 'us-central1').
        """
        project = get_project_id()
        url  = f"{CONTAINER_BASE}/{project}/locations/{location}/serverConfig"
        return await gcp_get(url)

    def _create_k8s_client_config(cluster_info: dict):
        """Create Kubernetes client configuration from cluster info."""
        import os
        from kubernetes.client.rest import ApiException
        
        try:
            # Extract cluster endpoint and certificate
            endpoint = cluster_info.get('endpoint')
            ca_cert = cluster_info.get('masterAuth', {}).get('clusterCaCertificate')
            
            if not endpoint or not ca_cert:
                raise Exception("Missing cluster endpoint or certificate")
            
            # Decode CA certificate
            ca_cert_decoded = base64.b64decode(ca_cert).decode('utf-8')
            
            # Get service account credentials
            from src.gcp_client import _get_credentials
            credentials = _get_credentials()
            
            # Create Kubernetes client configuration
            configuration = client.Configuration()
            configuration.host = f"https://{endpoint}"
            configuration.ssl_ca_cert = ca_cert_decoded
            configuration.api_key['authorization'] = f"Bearer {credentials.token}"
            
            return configuration
            
        except Exception as e:
            raise Exception(f"Failed to create K8s client config: {str(e)}")

    @mcp.tool()
    async def list_kubernetes_services(location: str, cluster_name: str, namespace: str = "all") -> dict:
        """
        List Kubernetes services deployed in a GKE cluster.

        Args:
            location (str): Region or zone where the cluster is located (e.g 'us-central1', 'europe-west2').
            cluster_name (str): Name of the GKE cluster.
            namespace (str): Kubernetes namespace (use 'all' for all namespaces, default: 'all').
        """
        try:
            project = get_project_id()
            
            # Get cluster details from GCP API
            url = f"{CONTAINER_BASE}/{project}/locations/{location}/clusters/{cluster_name}"
            cluster_info = await gcp_get(url)
            
            if isinstance(cluster_info, dict) and 'error' in cluster_info:
                return {"error": f"Failed to get cluster: {cluster_info['error']}"}
            
            # Create Kubernetes client configuration
            config_obj = _create_k8s_client_config(cluster_info)
            api_client = client.ApiClient(config_obj)
            v1 = client.CoreV1Api(api_client)
            
            services_list = []
            if namespace == "all":
                # Get services from all namespaces
                services = v1.list_service_for_all_namespaces()
            else:
                # Get services from specific namespace
                services = v1.list_namespaced_service(namespace)
            
            for svc in services.items:
                svc_data = {
                    "namespace": svc.metadata.namespace,
                    "name": svc.metadata.name,
                    "type": svc.spec.type,
                    "cluster_ip": svc.spec.cluster_ip,
                    "ports": []
                }
                
                if svc.spec.ports:
                    for port in svc.spec.ports:
                        svc_data["ports"].append({
                            "port": port.port,
                            "protocol": port.protocol or "TCP",
                            "target_port": port.target_port
                        })
                
                services_list.append(svc_data)
            
            return {
                "cluster": cluster_name,
                "location": location,
                "namespace": namespace,
                "services": services_list
            }
            
        except ApiException as e:
            return {
                "error": f"Kubernetes API error: {e.reason}",
                "status_code": e.status,
                "cluster": cluster_name
            }
        except Exception as e:
            return {"error": str(e), "cluster": cluster_name}

    @mcp.tool()
    async def list_kubernetes_pods(location: str, cluster_name: str, namespace: str = "all") -> dict:
        """
        List Kubernetes pods deployed in a GKE cluster.

        Args:
            location (str): Region or zone where the cluster is located (e.g 'us-central1', 'europe-west2').
            cluster_name (str): Name of the GKE cluster.
            namespace (str): Kubernetes namespace (use 'all' for all namespaces, default: 'all').
        """
        try:
            project = get_project_id()
            
            # Get cluster details from GCP API
            url = f"{CONTAINER_BASE}/{project}/locations/{location}/clusters/{cluster_name}"
            cluster_info = await gcp_get(url)
            
            if isinstance(cluster_info, dict) and 'error' in cluster_info:
                return {"error": f"Failed to get cluster: {cluster_info['error']}"}
            
            # Create Kubernetes client configuration
            config_obj = _create_k8s_client_config(cluster_info)
            api_client = client.ApiClient(config_obj)
            v1 = client.CoreV1Api(api_client)
            
            pods_list = []
            if namespace == "all":
                # Get pods from all namespaces
                pods = v1.list_pod_for_all_namespaces()
            else:
                # Get pods from specific namespace
                pods = v1.list_namespaced_pod(namespace)
            
            for pod in pods.items:
                pod_data = {
                    "namespace": pod.metadata.namespace,
                    "name": pod.metadata.name,
                    "phase": pod.status.phase,
                    "containers": []
                }
                
                if pod.spec.containers:
                    for container in pod.spec.containers:
                        pod_data["containers"].append({
                            "name": container.name,
                            "image": container.image
                        })
                
                pods_list.append(pod_data)
            
            return {
                "cluster": cluster_name,
                "location": location,
                "namespace": namespace,
                "pods": pods_list
            }
            
        except ApiException as e:
            return {
                "error": f"Kubernetes API error: {e.reason}",
                "status_code": e.status,
                "cluster": cluster_name
            }
        except Exception as e:
            return {"error": str(e), "cluster": cluster_name}

    @mcp.tool()
    async def list_kubernetes_deployments(location: str, cluster_name: str, namespace: str = "all") -> dict:
        """
        List Kubernetes deployments in a GKE cluster.

        Args:
            location (str): Region or zone where the cluster is located (e.g 'us-central1', 'europe-west2').
            cluster_name (str): Name of the GKE cluster.
            namespace (str): Kubernetes namespace (use 'all' for all namespaces, default: 'all').
        """
        try:
            project = get_project_id()
            
            # Get cluster details from GCP API
            url = f"{CONTAINER_BASE}/{project}/locations/{location}/clusters/{cluster_name}"
            cluster_info = await gcp_get(url)
            
            if isinstance(cluster_info, dict) and 'error' in cluster_info:
                return {"error": f"Failed to get cluster: {cluster_info['error']}"}
            
            # Create Kubernetes client configuration
            config_obj = _create_k8s_client_config(cluster_info)
            api_client = client.ApiClient(config_obj)
            apps_v1 = client.AppsV1Api(api_client)
            
            deployments_list = []
            if namespace == "all":
                # Get deployments from all namespaces
                deployments = apps_v1.list_deployment_for_all_namespaces()
            else:
                # Get deployments from specific namespace
                deployments = apps_v1.list_namespaced_deployment(namespace)
            
            for deployment in deployments.items:
                deploy_data = {
                    "namespace": deployment.metadata.namespace,
                    "name": deployment.metadata.name,
                    "replicas": deployment.spec.replicas,
                    "ready_replicas": deployment.status.ready_replicas or 0,
                    "updated_replicas": deployment.status.updated_replicas or 0
                }
                
                deployments_list.append(deploy_data)
            
            return {
                "cluster": cluster_name,
                "location": location,
                "namespace": namespace,
                "deployments": deployments_list
            }
            
        except ApiException as e:
            return {
                "error": f"Kubernetes API error: {e.reason}",
                "status_code": e.status,
                "cluster": cluster_name
            }
        except Exception as e:
            return {"error": str(e), "cluster": cluster_name}